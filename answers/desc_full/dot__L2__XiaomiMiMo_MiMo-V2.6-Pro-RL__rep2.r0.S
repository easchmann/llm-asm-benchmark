	.file	"dot.S"

	.text
	.globl	dot
	.type	dot, @function
	.p2align	4
dot:
	.cfi_startproc
	/*
	 * double dot(long n, const double *x, const double *y)
	 *
	 * System V AMD64 ABI:
	 *   rdi = n
	 *   rsi = x
	 *   rdx = y
	 *   result returned in xmm0 / ymm0 (low double)
	 *
	 * Strategy:
	 *   - process 16 doubles per iteration using four AVX accumulators
	 *   - then 8, then 4 remaining doubles
	 *   - remaining 1..3 doubles handled with a scalar SSE2 loop
	 *   - horizontally reduce the accumulators and return
	 *
	 * All loads are unaligned (vmovupd), so no alignment requirement on
	 * x or y.  Uses only SSE2/AVX/AVX2, no external calls, no AVX-512,
	 * no callee-saved registers touched.
	 */

	/* zero the four 256-bit accumulators and the scalar tail accumulator */
	vxorpd	%ymm0, %ymm0, %ymm0		/* acc 0: 4 doubles */
	vxorpd	%ymm1, %ymm1, %ymm1		/* acc 1: 4 doubles */
	vxorpd	%ymm2, %ymm2, %ymm2		/* acc 2: 4 doubles */
	vxorpd	%ymm3, %ymm3, %ymm3		/* acc 3: 4 doubles */
	vxorpd	%ymm8, %ymm8, %ymm8		/* scalar tail accumulator */

	cmpq	$16, %rdi
	jb	.Llt16

	.p2align	4
.Lloop16:
	vmovupd	  0(%rsi), %ymm4
	vmovupd	 32(%rsi), %ymm5
	vmovupd	 64(%rsi), %ymm6
	vmovupd	 96(%rsi), %ymm7

	vmulpd	  0(%rdx), %ymm4, %ymm4
	vmulpd	 32(%rdx), %ymm5, %ymm5
	vmulpd	 64(%rdx), %ymm6, %ymm6
	vmulpd	 96(%rdx), %ymm7, %ymm7

	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$128, %rsi
	addq	$128, %rdx
	subq	$16, %rdi
	cmpq	$16, %rdi
	jae	.Lloop16

.Llt16:
	cmpq	$8, %rdi
	jb	.Llt8

	/* 8 elements: two 256-bit vectors */
	vmovupd	  0(%rsi), %ymm4
	vmovupd	 32(%rsi), %ymm5
	vmulpd	  0(%rdx), %ymm4, %ymm4
	vmulpd	 32(%rdx), %ymm5, %ymm5
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1

	addq	$64, %rsi
	addq	$64, %rdx
	subq	$8, %rdi

.Llt8:
	cmpq	$4, %rdi
	jb	.Lscalar

	/* 4 elements: one 256-bit vector */
	vmovupd	  0(%rsi), %ymm4
	vmulpd	  0(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi

.Lscalar:
	testq	%rdi, %rdi
	je	.Lreduce

	.p2align	4
.Lscalar_loop:
	vmovsd	(%rsi), %xmm4
	vmulsd	(%rdx), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm8, %xmm8
	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rdi
	jne	.Lscalar_loop

.Lreduce:
	/* combine the four vector accumulators */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	/* horizontal sum of the 4 doubles in ymm0 */
	vextractf128	$1, %ymm0, %xmm4	/* xmm4 = high 2 lanes     */
	vaddpd	%xmm4, %xmm0, %xmm0		/* [s0+s2, s1+s3]          */
	vunpckhpd %xmm0, %xmm0, %xmm4		/* [s1+s3, s1+s3]          */
	vaddsd	%xmm4, %xmm0, %xmm0		/* s0+s1+s2+s3             */
	vaddsd	%xmm8, %xmm0, %xmm0		/* plus scalar tail sum    */

	vzeroupper
	ret
	.cfi_endproc
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
