	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# rdi = n, rsi = x, result returned in xmm0
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = 0.0 (vector accumulator)
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4 (vector loop bound)
	xorq	%rcx, %rcx		# i = 0

	# ---- vector part: 4 doubles per iteration ----
	cmpq	%rax, %rcx
	jge	.Lreduce
.Lvector_loop:
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3] (unaligned)
	vmulpd	%ymm1, %ymm1, %ymm1	# square each lane
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lvector_loop

.Lreduce:
	# ---- reduce 4 lanes of ymm0 into low lane of xmm0 ----
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0	# add lane pairs
	vhaddpd	%xmm0, %xmm0, %xmm0	# low lane = sum of the two lanes

	# ---- scalar part: tail (and everything when n < 4) ----
	cmpq	%rdi, %rcx
	jge	.Lsqrt
.Lscalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1	# load x[i]
	vmulsd	%xmm1, %xmm1, %xmm1	# square it
	vaddsd	%xmm1, %xmm0, %xmm0	# accumulate
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lscalar_loop

.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0	# result = sqrt(sum of squares)
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
