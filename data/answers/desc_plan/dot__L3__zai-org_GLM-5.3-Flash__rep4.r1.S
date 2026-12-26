# double dot(long n, const double *x, const double *y)
# System V AMD64: rdi = n, rsi = x, rdx = y; result in xmm0.
# AVX main loop (4 doubles), SSE2 pair tail, scalar leftover.

	.text
	.globl dot
	.type   dot, @function
dot:
	# rcx = number of groups of 4 doubles = n >> 2
	movq	%rdi, %rcx
	shrq	$2, %rcx
	# r8 = remainder r = n & 3  (0..3)
	movq	%rdi, %r8
	andq	$3, %r8

	# main accumulator: 4-lane partial sums
	vxorps	%ymm0, %ymm0, %ymm0

	# ---- AVX main loop: 4 doubles per iteration ----
	testq	%rcx, %rcx
	je	.Lpair

.Lloop:
	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdx), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lloop

.Lpair:
	# fold high 128 bits of accumulator into low half
	# (must be done before vzeroupper, which zeroes the upper halves)
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vzeroupper

	# ---- SSE2 pair tail: process 2 doubles while r >= 2 ----
	movq	%r8, %r9
	shrq	$1, %r9		# p = r >> 1  (0 or 1)
	pxor	%xmm3, %xmm3	# pair-tail accumulator = 0
	testq	%r9, %r9
	je	.Lscalar

.Lpairloop:
	movupd	(%rsi), %xmm1
	movupd	(%rdx), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm3
	addq	$16, %rsi
	addq	$16, %rdx
	decq	%r9
	jnz	.Lpairloop

.Lscalar:
	# ---- scalar tail: one leftover element if r is odd ----
	pxor	%xmm4, %xmm4	# 0 if there is no scalar tail
	testq	$1, %r8
	je	.Lfinal
	movsd	(%rsi), %xmm1
	mulsd	(%rdx), %xmm1
	addsd	%xmm1, %xmm4

.Lfinal:
	# fold pair-tail accumulator into the reduced 2-double accumulator
	addpd	%xmm3, %xmm0
	# horizontal add without vhaddpd immediate-form compatibility issues:
	# xmm1 = high double of xmm0; add it into the low lane
	movhlps	%xmm0, %xmm1
	addsd	%xmm1, %xmm0
	# fold in the scalar leftover (adds 0 when absent)
	addsd	%xmm4, %xmm0
	ret
	.size   dot, .-dot
