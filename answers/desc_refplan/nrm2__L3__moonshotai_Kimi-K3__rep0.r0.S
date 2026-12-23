	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# rdi = n, rsi = x; result returned in xmm0
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = multiple-of-4 bound (n & -4)
	vxorpd	%ymm0, %ymm0, %ymm0		# ymm0 = vector accumulator = 0
	xorq	%rcx, %rcx			# i = 0
	cmpq	%rax, %rcx
	jge	.Lreduce			# skip vector part if n < 4

.Lvec:						# process 4 doubles per iteration
	vmovupd	(%rsi,%rcx,8), %ymm1		# load x[i..i+3] (unaligned)
	vmulpd	%ymm1, %ymm1, %ymm1		# square each lane
	vaddpd	%ymm1, %ymm0, %ymm0		# accumulate
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lvec

.Lreduce:					# reduce 4 lanes into low lane of xmm0
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = upper two lanes
	vaddpd	%xmm1, %xmm0, %xmm0		# lane0' = lane0+lane2, lane1' = lane1+lane3
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1[0] = xmm0[1]
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0[0] = full partial sum

.Lscalar:					# handle the tail (i < n)
	cmpq	%rdi, %rcx
	jge	.Lsqrt
	vmovsd	(%rsi,%rcx,8), %xmm1		# load x[i]
	vmulsd	%xmm1, %xmm1, %xmm1		# square it
	vaddsd	%xmm1, %xmm0, %xmm0		# accumulate
	incq	%rcx
	jmp	.Lscalar

.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0		# xmm0[0] = sqrt(sum of squares)
	vzeroupper
	ret
	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
