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
	# Since vbroadcastsd is memory-only, store a on stack and broadcast
	subq	$16, %rsp
	vmovsd	%xmm0, (%rsp)
	vbroadcastsd	(%rsp), %ymm0
	addq	$16, %rsp

	# Vector loop: process 4 doubles at a time
	# rdi = element index (starts at 0)
	movq	$0, %rdi

.Lvector_loop:
	cmpq	%rax, %rdi
	jge	.Lscalar_loop_start		# if rdi >= rax, go to scalar part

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
	jmp	.Lvector_loop

.Lscalar_loop_start:
	# Scalar loop for remaining elements
	# rdi = number of elements done (multiple of 4)
	# rcx = n
	cmpq	%rcx, %rdi
	jge	.Lend

.Lscalar_loop:
	# y[rdi] = a * x[rdi] + y[rdi]
	vmovsd	(%rsi, %rdi, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdx, %rdi, 8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx, %rdi, 8)
	addq	$1, %rdi
	cmpq	%rcx, %rdi
	jl	.Lscalar_loop

.Lend:
	vzeroupper
	ret
	.size axpy, .-axpy
