/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:
 *   rdi = n  (n >= 1)
 *   rsi = x
 *   rdx = y
 *   return value in xmm0
 *
 * Strategy: AVX 4-wide double vector loop with an unaligned-friendly
 * element-by-element scalar tail (SSE2-compatible VEX-encoded ops).
 */

	.text
	.globl	dot
	.type	dot, @function
dot:
	/* %r8 = remaining element count */
	movq	%rdi, %r8

	/* zero the accumulator (scalar view) */
	vxorpd	%xmm0, %xmm0, %xmm0

	cmpq	$4, %r8
	jb	.Lscalar

	/* zero the vector accumulator */
	vxorpd	%ymm0, %ymm0, %ymm0

.Lvec_loop:
	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdx), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %r8
	cmpq	$4, %r8
	jae	.Lvec_loop

	/* reduce the 4-lane accumulator down to a single double in xmm0 */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* xmm0 = [s0+s2, s1+s3] */
	vhaddpd	%xmm0, %xmm0, %xmm0	/* xmm0 = [s0+s2+s1+s3, ...] */
	vhaddpd	%xmm0, %xmm0, %xmm0
	vzeroupper

.Lscalar:
	testq	%r8, %r8
	je	.Ldone

.Lscalar_loop:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8
	jnz	.Lscalar_loop

.Ldone:
	ret
	.size	dot, .-dot
