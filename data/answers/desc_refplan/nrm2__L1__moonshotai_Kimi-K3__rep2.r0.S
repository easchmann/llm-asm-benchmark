/* nrm2: Euclidean norm of a double-precision vector.
 *
 *   double nrm2(long n, const double *x)
 *
 * System V calling convention:
 *   rdi = n (number of elements, n >= 1)
 *   rsi = x (pointer to n doubles)
 *   xmm0 = returned result
 *
 * Computes s = sum_{i=0}^{n-1} x[i]*x[i], returns sqrt(s).
 * Uses AVX 256-bit vectors for the bulk and SSE for the tail
 * and horizontal reduction. Only caller-saved registers are used.
 */

	.text
	.globl	nrm2
	.type	nrm2, @function

nrm2:
	vxorpd	%ymm0, %ymm0, %ymm0	/* ymm0 = 0: vector accumulator */

	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n rounded down to multiple of 4 */

	xorl	%ecx, %ecx		/* i = 0 */

	/* Vector loop: process 4 elements per iteration. */
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1	/* load x[i..i+3] (unaligned) */
	vmulpd	%ymm1, %ymm1, %ymm1	/* square each lane */
	vaddpd	%ymm1, %ymm0, %ymm0	/* accumulate */
	addq	$4, %rcx
	jmp	.Lvec

	/* Horizontal reduction of the 4 lanes into the low lane of xmm0. */
.Lreduce:
	vextractf128 $1, %ymm0, %xmm1	/* xmm1 = upper two lanes */
	vaddpd	%xmm1, %xmm0, %xmm0	/* lane0 += lane2, lane1 += lane3 */
	vunpckhpd %xmm0, %xmm0, %xmm1	/* xmm1[0] = lane1 of xmm0 */
	vaddsd	%xmm1, %xmm0, %xmm0	/* xmm0[0] = total of vector part */

	/* Scalar tail: handles the remaining n mod 4 elements
	   (and the whole array when n < 4). */
.Ltail:
	cmpq	%rdi, %rcx
	jae	.Lsqrt
	vmovsd	(%rsi,%rcx,8), %xmm1	/* load x[i] */
	vmulsd	%xmm1, %xmm1, %xmm1	/* square it */
	vaddsd	%xmm1, %xmm0, %xmm0	/* accumulate */
	incq	%rcx
	jmp	.Ltail

.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0	/* result = sqrt(s) */
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section .note.GNU-stack,"",@progbits
