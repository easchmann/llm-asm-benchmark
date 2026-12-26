	.text
	.globl scal
	.type scal, @function
scal:
	# Parameters (System V AMD64 ABI):
	# rdi = n (long)
	# xmm0 = a (double)
	# rsi = x (double *)

	cmpq	$0, %rdi
	jle	.Ldone

	# Use a loop over the elements
	# We'll use rax as index (in elements)
	movq	%rdi, %rcx		# total elements
	# xmm0 = a

	movq	$0, %rax		# i = 0

.Lloop:
	# Check if we have at least 2 more elements remaining
	# to do pairs, otherwise do single
	movq	%rcx, %rdx
	subq	%rax, %rdx		# remaining = n - i
	cmpq	$2, %rdx
	jl	.Ldo_single

	# Process two elements: x[i], x[i+1]
	# base address for x[i] = rsi + rax*8
	leaq	(%rsi, %rax, 8), %r8

	# Load x[i] and x[i+1]
	movsd	0(%r8), %xmm1
	movsd	8(%r8), %xmm2
	# Multiply by a
	mulsd	%xmm0, %xmm1
	mulsd	%xmm0, %xmm2
	# Store back
	movsd	%xmm1, 0(%r8)
	movsd	%xmm2, 8(%r8)

	addq	$2, %rax
	cmpq	%rax, %rcx
	jl	.Lloop
	jmp	.Ldone

.Ldo_single:
	# Only one element left: x[n-1]
	leaq	(%rsi, %rax, 8), %r8
	movsd	0(%r8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 0(%r8)

.Ldone:
	ret

	.size scal, .-scal
