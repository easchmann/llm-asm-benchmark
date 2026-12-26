	.text
	.globl axpy
	.type axpy, @function
axpy:
	# System V x86-64:
	#   rdi = n
	#   rsi = x (const double*)
	#   rdx = y (double*)
	#   xmm0 = a (double)

	# Save n in rcx for scalar loop
	# rax = n rounded down to multiple of 4 (end of vector part)
	movq	%rdi, %rcx
	movq	%rdi, %rax
	andq	$-4, %rax

	# Broadcast scalar a from xmm0 to all 4 lanes of ymm0
	# Since vbroadcastsd is memory-only, we use a different approach:
	# Store a on stack and broadcast from memory
	subq	$32, %rsp
	vmovsd	%xmm0, 16(%rsp)
	vbroadcastsd	16(%rsp), %ymm0
	addq	$32, %rsp

	# Vector loop: process 4 doubles at a time
	# rdi = element index (starts at 0)
	movq	$0, %rdi

1:
	cmpq	%rax, %rdi
	jge	2f		# if rdi >= rax, go to scalar part

	# Load 4 doubles from x
	vmovupd	(%rsi, %rdi, 8), %ymm1
	# Multiply by a (ymm0 has a broadcast)
	vmulpd	%ymm0, %ymm1, %ymm1
	# Add 4 doubles from y
	vmovupd	(%rdx, %rdi, 8), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	# Store result to y
	vmovupd	%ymm1, (%rdx, %rdi, 8)

	# Next 4 elements
	addq	$4, %rdi
	jmp	1b

2:
	# Scalar loop for remaining elements
	# rdi = number of elements done (multiple of 4)
	# rcx = n
	cmpq	%rcx, %rdi
	jge	3f		# if no remaining, skip

3a:
	# y[rdi] = a * x[rdi] + y[rdi]
	vmovsd	(%rsi, %rdi, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdx, %rdi, 8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx, %rdi, 8)
	addq	$1, %rdi
	cmpq	%rcx, %rdi
	jl	3a

3:
	vzeroupper
	ret
	.size axpy, .-axpy
