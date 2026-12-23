/*
 * void axpy(long n, double a, const double *x, double *y)
 *   y[i] = a * x[i] + y[i]   for i = 0 .. n-1
 *
 * System V AMD64: n in rdi, a in xmm0, x in rsi, y in rdx.
 * Uses AVX (256-bit, 4 doubles) + AVX2 (vbroadcastsd).
 */

	.text
	.p2align 4
	.globl	axpy
	.type	axpy, @function
axpy:
	/* rdi = n, rsi = x, rdx = y, xmm0 = a
	 * rcx = i (element index)
	 * rax = n rounded down to a multiple of 4 (end of the vector part)
	 * ymm0 = a broadcast to all 4 lanes (its low lane is still a)
	 * ymm1 / xmm1 = temporary
	 * Only caller-saved registers are used: nothing is saved, no stack use.
	 */
	vbroadcastsd	%xmm0, %ymm0		/* ymm0 = [a a a a] */

	movq	%rdi, %rax
	andq	$-4, %rax			/* rax = n & ~3 */

	xorl	%ecx, %ecx			/* i = 0 */

	/* ---- vector part: 4 doubles per iteration ---- */
	.p2align 4
.Lvec:
	cmpq	%rax, %rcx
	jge	.Lsca				/* test before the first iteration */

	vmovupd	(%rsi,%rcx,8), %ymm1		/* ymm1 = x[i..i+3]  (unaligned) */
	vmulpd	%ymm0, %ymm1, %ymm1		/* ymm1 = a * x[i..i+3] */
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	/* ymm1 = a*x + y */
	vmovupd	%ymm1, (%rdx,%rcx,8)		/* y[i..i+3] = ymm1 */

	addq	$4, %rcx
	jmp	.Lvec

	/* ---- scalar part: the remaining n % 4 elements (or all of them if n < 4) ---- */
	.p2align 4
.Lsca:
	cmpq	%rdi, %rcx
	jge	.Ldone				/* test before the first iteration */

	vmovsd	(%rsi,%rcx,8), %xmm1		/* xmm1 = x[i] */
	vmulsd	%xmm0, %xmm1, %xmm1		/* xmm1 = a * x[i] (xmm0 lane 0 still holds a) */
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	/* xmm1 = a*x[i] + y[i] */
	vmovsd	%xmm1, (%rdx,%rcx,8)		/* y[i] = xmm1 */

	incq	%rcx
	jmp	.Lsca

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
