	.text
	.globl fft
	.type fft, @function

/* void fft(long n, const double *tw, const double *x, double *y)
   rdi = n, rsi = tw, rdx = x, rcx = y                             */

fft:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r8		/* n */
	cmpq	$1, %r8
	jne	.Lbitrev

	/* n == 1: plain copy of one complex number, no stages */
	vmovupd	(%rdx), %xmm0
	vmovupd	%xmm0, (%rcx)
	jmp	.Ldone

/* ---------------- bit-reversal permutation copy ---------------- */
/*  r9 = r (reversed counter), rax = i, r10 = n>>1, rdx = &x[2*i]  */
.Lbitrev:
	xorl	%r9d, %r9d
	xorl	%eax, %eax
	movq	%r8, %r10
	shrq	$1, %r10
.Lbr_loop:
	vmovupd	(%rdx), %xmm0		/* x[2i], x[2i+1] */
	movq	%r9, %r11
	shlq	$4, %r11		/* 16*r */
	vmovupd	%xmm0, (%rcx,%r11)	/* y[2r], y[2r+1] */
	addq	$16, %rdx
	movq	%r10, %r11		/* mask = n>>1 */
.Lbr_up:
	testq	%r11, %r9
	jz	.Lbr_ins
	xorq	%r11, %r9
	shrq	$1, %r11
	jmp	.Lbr_up
.Lbr_ins:
	orq	%r11, %r9
	incq	%rax
	cmpq	%r8, %rax
	jb	.Lbr_loop

/* ---------------- stage len = 2 (half = 1, w = tw[0..1]) -------- */
	vbroadcastsd	(%rsi), %ymm10		/* wr, wr, wr, wr */
	vbroadcastsd	8(%rsi), %ymm11		/* wi, wi, wi, wi */

	cmpq	$2, %r8
	jne	.Ls2_vec

	/* n == 2: exactly one butterfly, and len = 2 is the last stage */
	vmovupd	(%rcx), %xmm0			/* a = (ar, ai) */
	vmovupd	16(%rcx), %xmm1			/* b = (br, bi) */
	vshufpd	$1, %xmm1, %xmm1, %xmm4		/* (bi, br) */
	vmulpd	%xmm1, %xmm10, %xmm2		/* (wr*br, wr*bi) */
	vmulpd	%xmm4, %xmm11, %xmm3		/* (wi*bi, wi*br) */
	vaddsubpd %xmm3, %xmm2, %xmm2		/* t = (tr, ti) */
	vaddpd	%xmm2, %xmm0, %xmm5
	vsubpd	%xmm2, %xmm0, %xmm6
	vmovupd	%xmm5, (%rcx)
	vmovupd	%xmm6, 16(%rcx)
	jmp	.Ldone

	/* n >= 4: two len-2 blocks (4 complex numbers) per iteration */
.Ls2_vec:
	movq	%rcx, %rax
	movq	%r8, %r9
	shrq	$2, %r9				/* n/4 iterations */
.Ls2_loop:
	vmovupd	(%rax), %ymm0			/* a0, b0 */
	vmovupd	32(%rax), %ymm1			/* a1, b1 */
	vperm2f128 $0x20, %ymm1, %ymm0, %ymm2	/* A = (a0, a1) */
	vperm2f128 $0x31, %ymm1, %ymm0, %ymm3	/* B = (b0, b1) */
	vshufpd	$0x5, %ymm3, %ymm3, %ymm4	/* (bi, br) x2 */
	vmulpd	%ymm3, %ymm10, %ymm5
	vmulpd	%ymm4, %ymm11, %ymm6
	vaddsubpd %ymm6, %ymm5, %ymm5		/* T */
	vaddpd	%ymm5, %ymm2, %ymm6		/* A + T */
	vsubpd	%ymm5, %ymm2, %ymm7		/* A - T */
	vperm2f128 $0x20, %ymm7, %ymm6, %ymm0
	vperm2f128 $0x31, %ymm7, %ymm6, %ymm1
	vmovupd	%ymm0, (%rax)
	vmovupd	%ymm1, 32(%rax)
	addq	$64, %rax
	decq	%r9
	jnz	.Ls2_loop

/* ---------------- stages len = 4, 8, ..., n --------------------- */
/*  r10 = half (complex), r11 = step = n/len = number of blocks     */
	movq	$2, %r10
	movq	%r8, %r11
	shrq	$2, %r11
	testq	%r11, %r11
	jz	.Ldone
.Lstage:
	movq	%r11, %r13
	shlq	$4, %r13		/* tstride = 16*step bytes */
	movq	%r10, %r15
	shlq	$4, %r15		/* 16*half bytes = a->b offset */
	movq	%rcx, %r14		/* pa = y + 2*s */
	movq	%r11, %rbx		/* block counter = n/len */
.Lblk:
	movq	%r14, %rax		/* qa */
	movq	%rsi, %rbp		/* ptw */
	movq	%r10, %r9
	shrq	$1, %r9			/* half/2 iterations (half is even) */
.Lj:
	vmovupd	(%rbp), %xmm7
	vinsertf128 $1, (%rbp,%r13), %ymm7, %ymm7   /* W = (wr0,wi0,wr1,wi1) */
	vmovupd	(%rax,%r15), %ymm1	/* B */
	vmovddup %ymm7, %ymm2		/* (wr0,wr0,wr1,wr1) */
	vshufpd	$0xF, %ymm7, %ymm7, %ymm3	/* (wi0,wi0,wi1,wi1) */
	vshufpd	$0x5, %ymm1, %ymm1, %ymm4	/* (bi,br) x2 */
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddsubpd %ymm3, %ymm2, %ymm2	/* T = (tr,ti) x2 */
	vmovupd	(%rax), %ymm0		/* A */
	vaddpd	%ymm2, %ymm0, %ymm5
	vsubpd	%ymm2, %ymm0, %ymm6
	vmovupd	%ymm5, (%rax)
	vmovupd	%ymm6, (%rax,%r15)
	addq	$32, %rax
	leaq	(%rbp,%r13,2), %rbp
	decq	%r9
	jnz	.Lj

	leaq	(%r14,%r15,2), %r14	/* next block: s += len */
	decq	%rbx
	jnz	.Lblk

	shlq	$1, %r10		/* half *= 2 */
	shrq	$1, %r11		/* step /= 2 */
	jnz	.Lstage

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	fft, .-fft
	.section	.note.GNU-stack,"",@progbits
