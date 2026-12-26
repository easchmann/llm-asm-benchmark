# double dot(long n, const double *x, const double *y)
# System V AMD64, GNU assembler, AT&T syntax
# rdi = n, rsi = x, rdx = y ; result in xmm0 (low double)
#
# Strategy:
#   - AVX main loop: 16 doubles per iteration (4 x 256-bit vectors,
#     4 independent accumulators), count = n / 16.
#   - Cleanup: floor((n & 15) / 4) blocks of 4 doubles (one YMM each),
#     pointer advanced by 32 bytes per block (matches the 4 doubles).
#   - Final cleanup: (n & 15) & 3 scalar doubles.
#   - Horizontal reduction of accumulators, scalar remainder folded in.

	.text
	.globl dot
	.type  dot, @function
dot:
	# zero the four vector accumulators
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# trip counts
	movq	%rdi, %rax
	shrq	$4, %rax		# main-loop iterations = n / 16
	andq	$15, %rdi		# remaining elements = n & 15
	testq	%rax, %rax
	je	.Lno_main

.Lmain_loop:
	vmovupd	  0(%rsi), %ymm4
	vmovupd	 32(%rsi), %ymm5
	vmovupd	 64(%rsi), %ymm6
	vmovupd	 96(%rsi), %ymm7
	vmovupd	  0(%rdx), %ymm8
	vmovupd	 32(%rdx), %ymm9
	vmovupd	 64(%rdx), %ymm10
	vmovupd	 96(%rdx), %ymm11
	vmulpd	%ymm8,  %ymm4,  %ymm8
	vaddpd	%ymm8,  %ymm0,  %ymm0
	vmulpd	%ymm9,  %ymm5,  %ymm9
	vaddpd	%ymm9,  %ymm1,  %ymm1
	vmulpd	%ymm10, %ymm6,  %ymm10
	vaddpd	%ymm10, %ymm2,  %ymm2
	vmulpd	%ymm11, %ymm7,  %ymm11
	vaddpd	%ymm11, %ymm3,  %ymm3
	addq	$128, %rsi
	addq	$128, %rdx
	decq	%rax
	jnz	.Lmain_loop

.Lno_main:
	# cleanup blocks of 4 doubles (one YMM, 32 bytes each)
	movq	%rdi, %rcx
	shrq	$2, %rcx		# 4-element block count
	andq	$3, %rdi		# leftover scalars
	vxorpd	%ymm4, %ymm4, %ymm4
	testq	%rcx, %rcx
	je	.Lreduce_prep

.Lcleanup4:
	vmovupd	(%rsi), %ymm5
	vmovupd	(%rdx), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lcleanup4

.Lreduce_prep:
	# fold the small-block accumulator into accumulator 0
	vaddpd	%ymm4, %ymm0, %ymm0

.Lscalar:
	vxorpd	%xmm4, %xmm4, %xmm4
	testq	%rdi, %rdi
	je	.Lreduce

.Lscalar_loop:
	vmovsd	(%rsi), %xmm5		# x[i]
	vmulsd	(%rdx), %xmm5, %xmm5	# x[i] * y[i]
	vaddsd	%xmm5, %xmm4, %xmm4
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lscalar_loop

.Lreduce:
	# horizontal reduction of the four ymm accumulators:
	# pairwise add 0+2, 1+3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	# extract high 128 bits, add to low -> two partial sums in xmm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	# fold the scalar cleanup accumulator into lane 0
	vaddsd	%xmm4, %xmm0, %xmm0
	# add the two lanes of xmm0 together: put lane 1 in xmm1, add
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1 = high double of xmm0
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0.lo = total sum

	vzeroupper
	ret
	.size	dot, .-dot
