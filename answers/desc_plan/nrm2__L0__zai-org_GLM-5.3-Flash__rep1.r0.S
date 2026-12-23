# double nrm2(long n, const double *x)
# System V AMD64: n -> RDI, x -> RSI, return double in XMM0
# Uses AVX for the main loop, SSE2 for tail/reduction. No AVX-512, no FMA, no calls.

	.text
	.globl nrm2
nrm2:
	# YMM1 = vector accumulator, start at zero
	vpxor	%ymm1, %ymm1, %ymm1

	# trip count for 4-double vector loop: rax = n >> 2
	movq	%rdi, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	jz	.Ltail

.Lvec_loop:
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$32, %rsi
	decq	%rax
	jnz	.Lvec_loop

.Ltail:
	# rem = n & 3
	movq	%rdi, %rcx
	andq	$3, %rcx

	# xmm3 = scalar/128-bit tail accumulator, zeroed
	pxor	%xmm3, %xmm3

	# if rem >= 2: process two doubles with a 128-bit load
	testq	$2, %rcx
	jz	.Lrem1
	movupd	(%rsi), %xmm2
	mulpd	%xmm2, %xmm2
	addpd	%xmm2, %xmm3
	addq	$16, %rsi

.Lrem1:
	# if rem is odd: process one double scalar
	testq	$1, %rcx
	jz	.Lreduce
	movsd	(%rsi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm3

.Lreduce:
	# horizontal reduction of YMM1 -> scalar
	vextractf128 $1, %ymm1, %xmm2
	addpd	%xmm2, %xmm1
	movapd	%xmm1, %xmm4
	unpckhpd %xmm4, %xmm4		# high lane into low lane
	addsd	%xmm4, %xmm1

	# add tail accumulator
	addsd	%xmm3, %xmm1

	# sqrt and return
	sqrtsd	%xmm1, %xmm0
	vzeroupper
	ret
