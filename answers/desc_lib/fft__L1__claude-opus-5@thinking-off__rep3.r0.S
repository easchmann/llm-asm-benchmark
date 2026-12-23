	.text
	.globl	fft
	.type	fft, @function

/*  void fft(long n, const double *tw, const double *x, double *y)
 *
 *      rdi = n, rsi = tw, rdx = x, rcx = y
 *
 *  Iterative radix-2 Cooley-Tukey, decimation in time:
 *
 *     1. copy x into y in bit-reversed order
 *     2. log2(n) butterfly stages with half-block size h = 1,2,4,...,n/2;
 *        inside a block the butterfly with index i uses the twiddle
 *        w(i*n/(2h)) = tw[i*n/(2h)].  That index is always < n/2, so the
 *        "w(m+n/2) = -w(m)" half of the table is never required.
 *
 *  Each butterfly:   p' = p + q*w,   q' = p - q*w
 *  Complex multiply uses  mul / mul / addsub  (AVX only, no FMA needed).
 */
fft:
	cmpq	$1, %rdi
	jg	.Lbig
/* ---- n == 1 :  y[0] = x[0] ---- */
	vmovupd	(%rdx), %xmm0
	vmovupd	%xmm0, (%rcx)
	ret

.Lbig:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r11
	shlq	$4, %r11		/* r11 = 16*n : byte length of x/y */
	movq	%rdi, %r10
	shlq	$3, %r10		/* r10 =  8*n : top bit of a byte index */

/* ------------- bit reversed copy :  y[rev(i)] = x[i] ---------------- */
	xorl	%r8d, %r8d		/* i      (byte offset in x) */
	xorl	%r9d, %r9d		/* rev(i) (byte offset in y) */
.Lbrev:
	vmovupd	(%rdx,%r8,1), %xmm0
	vmovupd	%xmm0, (%rcx,%r9,1)
	addq	$16, %r8
	movq	%r10, %rax		/* increment the reversed counter */
.Lbrev1:
	testq	%rax, %r9
	jz	.Lbrev2
	xorq	%rax, %r9
	shrq	$1, %rax
	jmp	.Lbrev1
.Lbrev2:
	orq	%rax, %r9
	cmpq	%r11, %r8
	jb	.Lbrev

/* ----------------------- stage  h = 1 ------------------------------- */
	vbroadcastf128	(%rsi), %ymm7		/* w = [tr,ti,tr,ti] */
	vpermilpd	$0x5, %ymm7, %ymm8	/*     [ti,tr,ti,tr] */
	cmpq	$32, %r11
	je	.Ls1tail			/* n == 2 */
	xorl	%r8d, %r8d
.Ls1:
	vmovupd	(%rcx,%r8,1), %ymm0		/* p0 q0 */
	vmovupd	32(%rcx,%r8,1), %ymm1		/* p1 q1 */
	vperm2f128	$0x20, %ymm1, %ymm0, %ymm2	/* P = p0 p1 */
	vperm2f128	$0x31, %ymm1, %ymm0, %ymm3	/* Q = q0 q1 */
	vmovddup	%ymm3, %ymm4			/* qr qr */
	vpermilpd	$0x0f, %ymm3, %ymm5		/* qi qi */
	vmulpd	%ymm7, %ymm4, %ymm4
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddsubpd	%ymm5, %ymm4, %ymm6		/* V = Q*w */
	vaddpd	%ymm6, %ymm2, %ymm0
	vsubpd	%ymm6, %ymm2, %ymm1
	vperm2f128	$0x20, %ymm1, %ymm0, %ymm2
	vperm2f128	$0x31, %ymm1, %ymm0, %ymm3
	vmovupd	%ymm2, (%rcx,%r8,1)
	vmovupd	%ymm3, 32(%rcx,%r8,1)
	addq	$64, %r8
	cmpq	%r11, %r8
	jb	.Ls1
	jmp	.Lstages

.Ls1tail:					/* exactly one butterfly */
	vmovupd	(%rcx), %xmm0
	vmovupd	16(%rcx), %xmm1
	vmovddup	%xmm1, %xmm2
	vpermilpd	$0x3, %xmm1, %xmm3
	vmulpd	%xmm7, %xmm2, %xmm2
	vmulpd	%xmm8, %xmm3, %xmm3
	vaddsubpd	%xmm3, %xmm2, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm5
	vsubpd	%xmm4, %xmm0, %xmm6
	vmovupd	%xmm5, (%rcx)
	vmovupd	%xmm6, 16(%rcx)

/* ------------------ stages  h = 2, 4, ..., n/2 ---------------------- */
.Lstages:
	movq	$32, %r12		/* hb    = 16*h                 */
	movq	%r10, %r13
	shrq	$1, %r13		/* stepb = 16*(n/(2h)) = 4*n    */
.Lstage:
	leaq	(%r12,%r12,1), %r14	/* block stride = 2*hb */
	cmpq	%r11, %r14
	ja	.Ldone
	xorl	%r15d, %r15d		/* block offset */
.Lblock:
	movq	%rsi, %rbx		/* twiddle cursor */
	leaq	(%rcx,%r15,1), %r8	/* p */
	leaq	(%r8,%r12,1), %r9	/* q */
	movq	%r9, %rbp		/* p end */
.Lbfly:
	vmovupd	(%r8), %ymm0			/* P : 2 complex */
	vmovupd	(%r9), %ymm1			/* Q : 2 complex */
	vmovupd	(%rbx), %xmm2
	vinsertf128	$1, (%rbx,%r13,1), %ymm2, %ymm2	/* T : 2 twiddles */
	vmovddup	%ymm1, %ymm3
	vpermilpd	$0x0f, %ymm1, %ymm4
	vpermilpd	$0x05, %ymm2, %ymm5
	vmulpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddsubpd	%ymm4, %ymm3, %ymm6	/* V = Q*T */
	vaddpd	%ymm6, %ymm0, %ymm7
	vsubpd	%ymm6, %ymm0, %ymm8
	vmovupd	%ymm7, (%r8)
	vmovupd	%ymm8, (%r9)
	addq	$32, %r8
	addq	$32, %r9
	leaq	(%rbx,%r13,2), %rbx
	cmpq	%rbp, %r8
	jb	.Lbfly
	addq	%r14, %r15
	cmpq	%r11, %r15
	jb	.Lblock
	movq	%r14, %r12		/* h *= 2    */
	shrq	$1, %r13		/* step /= 2 */
	jmp	.Lstage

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
