/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * Computes y = alpha*(A*x) + beta*(B*x), row by row, with a single
 * inner loop per row that keeps two dot products (A-row*x and
 * B-row*x) simultaneously.  alpha and beta are applied once per row
 * in scalar code, so tmp is not needed and is left untouched
 * (the spec only says tmp *may* be used as scratch).
 *
 * GNU assembler, AT&T syntax, System V x86-64, AVX (no AVX-512, no FMA).
 */
	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	/* Argument setup:
	 *   rdi = n, xmm0 = alpha, xmm1 = beta
	 *   rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y
	 */
	mov	%rdi, %rbp		/* rbp = n (saved copy) */
	mov	%rsi, %r12		/* r12 = A (current row pointer) */
	mov	%rdx, %r13		/* r13 = B (current row pointer) */
	mov	%rbp, %rbx		/* rbx = outer row counter (n) */

	vmovaps	%xmm0, %xmm2		/* xmm2 = alpha (scalar) */
	vmovaps	%xmm1, %xmm3		/* xmm3 = beta (scalar) */

.Lrow_loop:
	/* Zero both accumulators for this row */
	vxorpd	%ymm0, %ymm0, %ymm0	/* accA */
	vxorpd	%ymm1, %ymm1, %ymm1	/* accB */

	mov	%r8, %r14		/* r14 = x, restart at column 0 */

	/* Recompute inner counts (cheap, avoids spills) */
	mov	%rbp, %r15
	shr	$2, %r15		/* r15 = n >> 2  (vector trip count) */
	mov	%rbp, %r10
	and	$3, %r10		/* r10 = n & 3   (scalar tail count) */

	/* Vector inner loop: 4 doubles per iteration, x loaded once and
	 * shared by both the A and B multiply-add chains. */
	test	%r15, %r15
	jz	.Ltail
.Lvec:
	vmovupd	(%r12), %ymm4		/* 4 doubles of A row */
	vmulpd	(%r14), %ymm4, %ymm4	/* A[i][j..j+3] * x[j..j+3] */
	vaddpd	%ymm4, %ymm0, %ymm0	/* accA += product */

	vmovupd	(%r13), %ymm5		/* 4 doubles of B row */
	vmulpd	(%r14), %ymm5, %ymm5	/* B[i][j..j+3] * x[j..j+3] */
	vaddpd	%ymm5, %ymm1, %ymm1	/* accB += product */

	add	$32, %r12
	add	$32, %r13
	add	$32, %r14
	dec	%r15
	jnz	.Lvec

.Ltail:
	/* Scalar tail: last n & 3 elements, at most 3.  Runs in the low
	 * xmm lanes of the same (zero-initialized) accumulators, so the
	 * partial sums merge automatically. */
	test	%r10, %r10
	jz	.Lcombine
.Lsc:
	vmovsd	(%r12), %xmm4
	vmulsd	(%r14), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	vmovsd	(%r13), %xmm5
	vmulsd	(%r14), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1

	add	$8, %r12
	add	$8, %r13
	add	$8, %r14
	dec	%r10
	jnz	.Lsc

.Lcombine:
	/* y[i] = alpha*accA + beta*accB */
	mulsd	%xmm2, %xmm0
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm0
	vmovsd	%xmm0, (%r9)

	/* Advance: one double of y.  r12 and r13 were advanced by the
	 * inner loops by exactly n*8 bytes per row (vector part
	 * (n>>2)*32 plus tail (n&3)*8), so they already point at the
	 * start of the next row; no further row-stride add here. */
	add	$8, %r9

	dec	%rbx
	jnz	.Lrow_loop

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	gesummv, .-gesummv
