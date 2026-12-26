/* call-id: 004754 */
/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = x, rdx = y, result in xmm0.
 * Suitable for AVX machines (no AVX-512, no FMA required).
 *
 * Strategy:
 *   - Main loop processes 16 doubles per iteration with four
 *     independent 4-double accumulators (ymm0..ymm3).
 *   - Remaining elements (n % 16) are handled with scalar
 *     double arithmetic.
 *   - The four accumulators are reduced at the end.
 */
	.text
	.globl dot
	.type dot, @function
dot:
	/* zero the four accumulator vectors */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	xorl	%eax, %eax		/* i = 0 */
	movq	%rdi, %r8
	subq	$16, %r8		/* r8 = n - 16 (last full block start) */
	jl	.Ltail			/* n < 16: no full block */

.Lloop16:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmovupd	(%rdx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi,%rax,8), %ymm4
	vmovupd	32(%rdx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rsi,%rax,8), %ymm4
	vmovupd	64(%rdx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rsi,%rax,8), %ymm4
	vmovupd	96(%rdx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$16, %rax		/* i += 16 */
	cmpq	%r8, %rax		/* while (i <= n - 16) */
	jbe	.Lloop16

.Ltail:
	/* scalar handling of the remaining n - i elements */
	cmpq	%rdi, %rax
	jae	.Lreduce
.Ltail_loop:
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ltail_loop

.Lreduce:
	/* fold the four lane-accumulated partial sums into one */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0

	/* horizontal sum of the 4 doubles in ymm0 */
	vextractf128 $1, %ymm0, %xmm1	/* xmm1 = high 128 bits of ymm0 */
	vaddpd	%xmm1, %xmm0, %xmm0	/* lane-wise sum of the two halves */
	vpermilpd $1, %xmm0, %xmm1	/* swap the two remaining doubles */
	vaddsd	%xmm1, %xmm0, %xmm0	/* total in the low 64 bits */

	vzeroupper
	ret
	.size dot, .-dot
