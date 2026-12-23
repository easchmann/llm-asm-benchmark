/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * System V AMD64: rdi = n, xmm0 = a, rsi = x, rdx = y.
 * Computes y[i] = a * x[i] + y[i] for i in [0, n).
 */

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	/* Broadcast the scalar a into all four 64-bit lanes.
	 * xmm0[0] still holds a afterwards, used by the scalar part. */
	vbroadcastsd	%xmm0, %ymm0

	/* Vector loop limit: largest multiple of 4 that is <= n. */
	movq	%rdi, %rax
	andq	$-4, %rax

	xorq	%rcx, %rcx			/* i = 0 */
	cmpq	%rax, %rcx
	jae	.Lscalar			/* n < 4 -> vector part is empty */

	.p2align 4
.Lvloop:
	vmovupd	(%rsi,%rcx,8), %ymm1		/* ymm1 = x[i..i+3] */
	vmulpd	%ymm0, %ymm1, %ymm1		/* ymm1 = a * x[i..i+3] */
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	/* ymm1 = a*x[i..i+3] + y[i..i+3] */
	vmovupd	%ymm1, (%rdx,%rcx,8)		/* store back to y */
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvloop

	.p2align 4
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone

	.p2align 4
.Lsloop:
	vmovsd	(%rsi,%rcx,8), %xmm1		/* x[i] */
	vmulsd	%xmm0, %xmm1, %xmm1		/* a * x[i] */
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	/* a * x[i] + y[i] */
	vmovsd	%xmm1, (%rdx,%rcx,8)		/* y[i] = ... */
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lsloop

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
