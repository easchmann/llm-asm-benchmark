/*
 * void scal(long n, double a, double *x)
 *
 * System V AMD64: n -> rdi, a -> xmm0 (low double), x -> rsi.
 * Computes x[i] = a * x[i] for i in [0, n).
 * Uses AVX/AVX2 (no AVX-512). Leaf function, no calls.
 */

	.text
	.globl scal
	.type  scal, @function
scal:
	/* rcx = number of full 4-double vectors = n >> 2 */
	movq	%rdi, %rcx
	shrq	$2, %rcx

	/* rdx = remainder count = n & 3 */
	movq	%rdi, %rdx
	andq	$3, %rdx

	/* ymm0 = a broadcast to all 4 lanes (AVX2) */
	vbroadcastsd %xmm0, %ymm0

	/* If no full vectors, go straight to the tail. */
	testq	%rcx, %rcx
	jz	.Ltail

.Lvec_loop:
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi
	decq	%rcx
	jnz	.Lvec_loop

.Ltail:
	/* Handle a pair of remaining elements (rdx & 2). */
	testq	$2, %rdx
	jz	.Lscalar_tail

	vmovddup %xmm0, %xmm2		/* a in both lanes of xmm2 */
	vmovupd	(%rsi), %xmm1
	vmulpd	%xmm2, %xmm1, %xmm1
	vmovupd	%xmm1, (%rsi)
	addq	$16, %rsi

.Lscalar_tail:
	/* Handle a single remaining element (rdx & 1). */
	testq	$1, %rdx
	jz	.Ldone

	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)

.Ldone:
	vzeroupper
	ret
	.size scal, .-scal
