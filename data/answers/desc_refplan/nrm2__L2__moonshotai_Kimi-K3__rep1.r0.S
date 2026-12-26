	.file	"nrm2.S"
	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# rdi = n, rsi = x, result in xmm0
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4 (vector loop bound)
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	xorl	%ecx, %ecx		# i = 0

	cmpq	%rax, %rcx
	jge	.Lreduce
.Lvec:					# process 4 doubles at a time
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lvec

.Lreduce:
	# horizontal sum: fold 4 lanes into low lane of xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# low lane += lane 2 of ymm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# low lane += lane 1

	cmpq	%rdi, %rcx
	jge	.Lsqrt
.Lscal:					# scalar tail (also handles n < 4)
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jl	.Lscal

.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
