/* x86-64 / System V — void fft(long n, const double *tw, const double *x, double *y) */
/* rdi = n, rsi = tw, rdx = x, rcx = y                                              */

	.text
	.globl	fft
	.type	fft, @function
fft:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	cmp	$1, %rdi
	jne	.Lbig
	/* n == 1: y[0] = x[0] */
	movupd	(%rdx), %xmm0
	movupd	%xmm0, (%rcx)
	jmp	.Lret

.Lbig:
/* ---------------- bit-reversal permuted copy: y[rev(j)] = x[j] ---------------- */
	mov	%rdx, %r11		/* px                       */
	xor	%r10, %r10		/* r = rev(j)               */
	mov	%rdi, %rax		/* j counter = n            */
	.p2align 4
.Lbr_loop:
	movupd	(%r11), %xmm0
	mov	%r10, %r8
	shl	$4, %r8
	movupd	%xmm0, (%rcx,%r8)
	add	$16, %r11
	/* reversed-counter increment: bit = n>>1; while (r&bit){r^=bit;bit>>=1;} r^=bit */
	mov	%rdi, %r8
	shr	$1, %r8
.Lbr_inc:
	test	%r8, %r10
	jz	.Lbr_set
	xor	%r8, %r10
	shr	$1, %r8
	jmp	.Lbr_inc
.Lbr_set:
	xor	%r8, %r10
	dec	%rax
	jnz	.Lbr_loop

/* ---------------------------- stage len = 2 (w = 1) --------------------------- */
	cmp	$2, %rdi
	jne	.Ls1_vec
	/* n == 2: single butterfly, and we are done */
	movupd	(%rcx), %xmm0
	movupd	16(%rcx), %xmm1
	movapd	%xmm0, %xmm2
	addpd	%xmm1, %xmm0
	subpd	%xmm1, %xmm2
	movupd	%xmm0, (%rcx)
	movupd	%xmm2, 16(%rcx)
	jmp	.Lret

.Ls1_vec:
	mov	%rcx, %r11
	mov	%rdi, %rax
	shr	$2, %rax		/* n/4 iterations, 2 butterflies each */
	.p2align 4
.Ls1:
	vmovupd	(%r11), %ymm0		/* [a0 b0] */
	vmovupd	32(%r11), %ymm1		/* [a1 b1] */
	vperm2f128 $0x20, %ymm1, %ymm0, %ymm2	/* [a0 a1] */
	vperm2f128 $0x31, %ymm1, %ymm0, %ymm3	/* [b0 b1] */
	vaddpd	%ymm3, %ymm2, %ymm4		/* [a0+b0 a1+b1] */
	vsubpd	%ymm3, %ymm2, %ymm5		/* [a0-b0 a1-b1] */
	vperm2f128 $0x20, %ymm5, %ymm4, %ymm0
	vperm2f128 $0x31, %ymm5, %ymm4, %ymm1
	vmovupd	%ymm0, (%r11)
	vmovupd	%ymm1, 32(%r11)
	add	$64, %r11
	dec	%rax
	jnz	.Ls1

/* ------------- stage len = 4 (h = 2, twiddles hoisted: tw[0], tw[n/4]) -------- */
	mov	%rdi, %r9
	shr	$2, %r9			/* step = n/4 (complex)   */
	mov	%r9, %r12
	shl	$4, %r12		/* step in bytes          */
	vmovupd	(%rsi), %xmm2			/* [w0r w0i]              */
	vinsertf128 $1, (%rsi,%r12), %ymm2, %ymm2	/* [w0r w0i w1r w1i] */
	vpermilpd $0x00, %ymm2, %ymm3		/* [wr wr wr' wr']        */
	vpermilpd $0x0f, %ymm2, %ymm4		/* [wi wi wi' wi']        */
	mov	%rcx, %r11
	mov	%rdi, %rax
	shr	$2, %rax		/* n/4 blocks of 4 complex */
	.p2align 4
.Ls2:
	vmovupd	32(%r11), %ymm1		/* b = [b0 b1]            */
	vpermilpd $0x05, %ymm1, %ymm5	/* [bi br bi' br']        */
	vmulpd	%ymm1, %ymm3, %ymm6	/* wr*b                   */
	vmulpd	%ymm5, %ymm4, %ymm7	/* wi*swap(b)             */
	vaddsubpd %ymm7, %ymm6, %ymm1	/* t = w*b                */
	vmovupd	(%r11), %ymm0		/* a                      */
	vaddpd	%ymm1, %ymm0, %ymm6
	vsubpd	%ymm1, %ymm0, %ymm7
	vmovupd	%ymm6, (%r11)
	vmovupd	%ymm7, 32(%r11)
	add	$64, %r11
	dec	%rax
	jnz	.Ls2

/* ----------------------- generic stages len = 8 .. n ------------------------- */
	mov	$4, %r8			/* h   = len/2            */
	mov	%rdi, %r9
	shr	$3, %r9			/* step = n/(2h)          */
	mov	%rdi, %r14
	shl	$4, %r14
	add	%rcx, %r14		/* yend = y + 16n         */
	cmp	%rdi, %r8
	jae	.Lret

	.p2align 4
.Lstage:
	mov	%r8, %r10
	shl	$5, %r10		/* block stride = 32h bytes */
	mov	%r8, %rdx
	shl	$4, %rdx		/* 16h bytes (a -> b)       */
	mov	%r9, %r12
	shl	$4, %r12		/* 16*step bytes            */
	lea	(%r12,%r12), %r13	/* 32*step bytes per k-pair */
	mov	%rcx, %r11		/* block base               */
	.p2align 4
.Lblock:
	mov	%r11, %rbx		/* a ptr  */
	lea	(%r11,%rdx), %rbp	/* b ptr  */
	mov	%rsi, %r15		/* tw ptr */
	mov	%r8, %rax
	shr	$1, %rax		/* h/2 k-pairs */
	.p2align 4
.Lk:
	vmovupd	(%r15), %xmm2			/* [wr wi]                 */
	vinsertf128 $1, (%r15,%r12), %ymm2, %ymm2	/* [wr wi wr' wi'] */
	vpermilpd $0x00, %ymm2, %ymm3		/* [wr wr wr' wr']         */
	vpermilpd $0x0f, %ymm2, %ymm4		/* [wi wi wi' wi']         */
	vmovupd	(%rbp), %ymm1			/* b = [br bi br' bi']     */
	vpermilpd $0x05, %ymm1, %ymm5		/* [bi br bi' br']         */
	vmulpd	%ymm1, %ymm3, %ymm6
	vmulpd	%ymm5, %ymm4, %ymm7
	vaddsubpd %ymm7, %ymm6, %ymm1		/* t = w*b                 */
	vmovupd	(%rbx), %ymm0			/* a                       */
	vaddpd	%ymm1, %ymm0, %ymm6
	vsubpd	%ymm1, %ymm0, %ymm7
	vmovupd	%ymm6, (%rbx)
	vmovupd	%ymm7, (%rbp)
	add	$32, %rbx
	add	$32, %rbp
	add	%r13, %r15
	dec	%rax
	jnz	.Lk

	add	%r10, %r11
	cmp	%r14, %r11
	jb	.Lblock

	add	%r8, %r8		/* h *= 2    */
	shr	$1, %r9			/* step /= 2 */
	cmp	%rdi, %r8
	jb	.Lstage

.Lret:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits
