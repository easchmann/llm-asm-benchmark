/*
 * void axpy(long n, double a, const double *x, double *y)
 * Computes y[i] = a * x[i] + y[i] for i = 0..n-1.
 * System V AMD64 ABI: n in RDI, a in XMM0, x in RSI, y in RDX.
 * Uses AVX2 (YMM) for main loop, SSE2 (XMM) for remainder.
 */
	.section .text
	.align 16
	.globl axpy
	.type axpy, @function

axpy:
	/* Broadcast scalar 'a' from xmm0 to all 4 lanes of ymm0 */
	vbroadcastsd	%xmm0, %ymm0

	/* Vector loop counter: RCX = n / 4 */
	mov	%rdi, %rcx
	shr	$2, %rcx

	/* Remainder counter: R8 = n % 4 */
	mov	%rdi, %r8
	and	$3, %r8

	/* Test if vector loop has any iterations */
	test	%rcx, %rcx
	jz	.Lremainder

.Lvector_loop:
	/* Load 4 doubles from x (unaligned) */
	vmovupd	(%rsi), %ymm1
	/* Load 4 doubles from y (unaligned) */
	vmovupd	(%rdx), %ymm2

	/* ymm1 = a * x */
	vmulpd	%ymm0, %ymm1, %ymm1
	/* ymm1 = a*x + y */
	vaddpd	%ymm2, %ymm1, %ymm1

	/* Store result to y */
	vmovupd	%ymm1, (%rdx)

	/* Advance pointers by 4 * 8 = 32 bytes */
	add	$32, %rsi
	add	$32, %rdx

	/* Decrement counter and loop */
	dec	%rcx
	jnz	.Lvector_loop

.Lremainder:
	/* Process remaining 0-3 elements with scalar SSE2 ops */
	test	%r8, %r8
	jz	.Ldone

.Lscalar_loop:
	/* Load x[i] */
	vmovsd	(%rsi), %xmm1
	/* Load y[i] */
	vmovsd	(%rdx), %xmm2

	/* xmm1 = a * x[i] */
	vmulsd	%xmm0, %xmm1, %xmm1
	/* xmm1 += y[i] */
	vaddsd	%xmm2, %xmm1, %xmm1

	/* Store y[i] */
	vmovsd	%xmm1, (%rdx)

	/* Advance pointers by 8 bytes */
	add	$8, %rsi
	add	$8, %rdx

	dec	%r8
	jnz	.Lscalar_loop

.Ldone:
	ret

	.size axpy, .-axpy
