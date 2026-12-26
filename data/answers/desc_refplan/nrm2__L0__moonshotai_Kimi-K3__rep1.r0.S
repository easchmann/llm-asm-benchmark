	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# rdi = n, rsi = x
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & -4 (vector loop bound)
	xorl	%ecx, %ecx			# rcx = i = 0
	vxorpd	%ymm0, %ymm0, %ymm0		# ymm0 = vector accumulator = 0

	# --- vector loop: 4 doubles per iteration, while i < (n & -4) ---
	cmpq	%rax, %rcx
	jge	.Lreduce
.Lvec:
	vmovupd	(%rsi,%rcx,8), %ymm1		# load x[i..i+3]
	vmulpd	%ymm1, %ymm1, %ymm1		# square each lane
	vaddpd	%ymm1, %ymm0, %ymm0		# accumulate
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lvec

	# --- horizontal reduction of ymm0 into low lane of xmm0 ---
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0		# fold 4 lanes into 2
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low = xmm0 high
	vaddsd	%xmm1, %xmm0, %xmm0		# fold 2 lanes into 1

	# --- scalar tail: while i < n ---
	cmpq	%rdi, %rcx
	jge	.Lsqrt
.Lscalar:
	vmovsd	(%rsi,%rcx,8), %xmm1		# load x[i]
	vmulsd	%xmm1, %xmm1, %xmm1		# square
	vaddsd	%xmm1, %xmm0, %xmm0		# accumulate
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lscalar

	# --- result = sqrt(s), returned in xmm0 ---
.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
