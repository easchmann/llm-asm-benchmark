# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
# AVX (256-bit), separate multiply and add (no FMA).
# Main loop is unrolled 4x (16 doubles per iteration) with four
# independent 4-lane accumulators so the add chain does not serialize.
# Remainder (n mod 16, at most 15 elements) is handled by a scalar loop.

	.text
	.globl	dot
	.type	dot, @function
	.p2align 4
dot:
	# 1. Clear the vector accumulators (each sums 4 partial lanes).
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# rax = n & -16 : elements processed by the unrolled vector loop
	# (multiple of 16). rcx counts it down.
	movq	%rdi, %rax
	andq	$-16, %rax

	# r8 / r9 walk x and y; rsi / rdx kept for the scalar tail.
	movq	%rsi, %r8
	movq	%rdx, %r9

	movq	%rax, %rcx
	testq	%rcx, %rcx
	je	.Lreduce

	.p2align 4
.Lvector_loop:
	vmovupd	  (%r8), %ymm4		# x[i..i+3]
	vmulpd	  (%r9), %ymm4, %ymm4	# * y[i..i+3]
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	 32(%r8), %ymm4		# x[i+4..i+7]
	vmulpd	 32(%r9), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	 64(%r8), %ymm4		# x[i+8..i+11]
	vmulpd	 64(%r9), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	 96(%r8), %ymm4		# x[i+12..i+15]
	vmulpd	 96(%r9), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$128, %r8
	addq	$128, %r9
	subq	$16, %rcx
	jne	.Lvector_loop

.Lreduce:
	# 3. Fold the four accumulators together, then reduce to a scalar.
	# Low lanes hold a0..a3 (partial sums of lanes 1..4 of each ymm).
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	# ymm0 low 128 bits = [a0, a1]; high 128 bits = [a2, a3].

	vextractf128	$1, %ymm0, %xmm1	# xmm1 = [a2, a3]
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [a0+a2, a1+a3]
	vunpckhpd %xmm0, %xmm0, %xmm1		# xmm1 low = (a1+a3)
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 = (a0+a2) + (a1+a3)

	# 4. Scalar part: i = rax (n & -16) .. n-1  (less than 16 elements).
	movq	%rax, %rcx
	cmpq	%rdi, %rcx
	jae	.Ldone
	.p2align 4
.Lscalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1		# x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	# 5. Result is in xmm0; clear upper AVX state and return.
	vzeroupper
	ret
	.size	dot, .-dot
