	.text
	.globl	axpy
	.type	axpy, @function
	.align	16
/*
 * void axpy(long n, double a, const double *x, double *y)
 *   n   -> %rdi
 *   a   -> %xmm0
 *   x   -> %rsi
 *   y   -> %rdx
 *
 * y[i] = a * x[i] + y[i]   for i in [0, n)
 *
 * Uses AVX/AVX2 only (no FMA, no AVX-512). Unaligned loads/stores so no
 * alignment assumptions are made about x or y.
 */
axpy:
	testq	%rdi, %rdi
	jle	.Ldone			/* n < 1 : nothing to do (defensive) */

	vbroadcastsd %xmm0, %ymm1	/* ymm1 = { a, a, a, a }  (AVX2 form) */
	xorq	%rax, %rax		/* i = 0 */

	movq	%rdi, %rcx
	andq	$-16, %rcx		/* main-loop element bound (mult. of 16) */
	jz	.Ltail4_setup

	.align	16
.Lloop16:
	vmovupd	(%rsi,%rax,8), %ymm2
	vmovupd	32(%rsi,%rax,8), %ymm3
	vmovupd	64(%rsi,%rax,8), %ymm4
	vmovupd	96(%rsi,%rax,8), %ymm5

	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm1, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm5, %ymm5

	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	32(%rdx,%rax,8), %ymm3, %ymm3
	vaddpd	64(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	96(%rdx,%rax,8), %ymm5, %ymm5

	vmovupd	%ymm2, (%rdx,%rax,8)
	vmovupd	%ymm3, 32(%rdx,%rax,8)
	vmovupd	%ymm4, 64(%rdx,%rax,8)
	vmovupd	%ymm5, 96(%rdx,%rax,8)

	addq	$16, %rax
	cmpq	%rcx, %rax
	jb	.Lloop16

.Ltail4_setup:
	movq	%rdi, %rcx
	andq	$-4, %rcx		/* bound for 4-at-a-time loop */
	cmpq	%rcx, %rax
	jae	.Ltail1_setup

	.align	16
.Lloop4:
	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lloop4

.Ltail1_setup:
	cmpq	%rdi, %rax
	jae	.Lend

	.align	16
.Lloop1:
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rdx,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lloop1

.Lend:
	vzeroupper
.Ldone:
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
