	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# rdi = n, rsi = x, result in xmm0
	movq	%rdi, %rax		# rax = n
	andq	$-4, %rax		# rax = n & -4 (vector-part bound)
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	xorq	%rcx, %rcx		# i = 0

	# Vector part: process 4 doubles per iteration
.Lvec:
	cmpq	%rax, %rcx
	jge	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3] (unaligned)
	vmulpd	%ymm1, %ymm1, %ymm1	# square each element
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate
	addq	$4, %rcx
	jmp	.Lvec

	# Reduce 4 lanes of ymm0 into scalar in low 64 bits of xmm0
.Lreduce:
	vextractf128 $1, %ymm0, %xmm1	# xmm1 = upper 2 lanes
	vaddpd	%xmm1, %xmm0, %xmm0	# 2 lanes remain
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1 low = xmm0 high lane
	vaddsd	%xmm1, %xmm0, %xmm0	# single sum in low lane

	# Scalar tail: elements i = (n & -4) .. n-1
.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1	# x[i] * x[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0	# sqrt(sum of squares)
	vzeroupper
	ret
	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
