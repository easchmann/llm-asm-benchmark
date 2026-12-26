	.text
	.globl	dot
	.type	dot, @function
	.p2align	5

/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:   n in %rdi, x in %rsi, y in %rdx, result in %xmm0
 *
 * Strategy:
 *   - 8 doubles per iteration with two independent 256-bit accumulators
 *   - then a 4-wide chunk, a 2-wide chunk and a final scalar element,
 *     so exactly n elements are read and each element is used exactly once
 *   - the odd tail elements accumulate into a *scalar* accumulator (%xmm6)
 *     using only vaddsd, so no value can end up stranded in an unused lane
 *   - horizontal reduction of the vector accumulators at the end
 */
dot:
	vxorpd	%ymm0, %ymm0, %ymm0		# acc0: 4 doubles
	vxorpd	%ymm1, %ymm1, %ymm1		# acc1: 4 doubles
	vxorpd	%xmm6, %xmm6, %xmm6		# scalar tail accumulator

	cmpq	$8, %rdi
	jb	.Ltail4

.Lloop8:
	vmovupd	(%rsi), %ymm2
	vmulpd	(%rdx), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	32(%rsi), %ymm3
	vmulpd	32(%rdx), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	addq	$64, %rsi
	addq	$64, %rdx
	subq	$8, %rdi
	cmpq	$8, %rdi
	jae	.Lloop8

.Ltail4:
	cmpq	$4, %rdi
	jb	.Ltail2
	vmovupd	(%rsi), %ymm2
	vmulpd	(%rdx), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi

.Ltail2:
	cmpq	$2, %rdi
	jb	.Ltail1
	vmovsd	(%rsi), %xmm2
	vmulsd	(%rdx), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6
	vmovsd	8(%rsi), %xmm3
	vmulsd	8(%rdx), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm6, %xmm6
	addq	$16, %rsi
	addq	$16, %rdx
	subq	$2, %rdi

.Ltail1:
	testq	%rdi, %rdi
	jz	.Lreduce
	vmovsd	(%rsi), %xmm2
	vmulsd	(%rdx), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6

.Lreduce:
	# combine the two vector accumulators (4 doubles each)
	vaddpd	%ymm1, %ymm0, %ymm0
	# fold 256 -> 128
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	# fold 128 -> 64
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	# add the scalar tail sum
	vaddsd	%xmm6, %xmm0, %xmm0

	vzeroupper
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
