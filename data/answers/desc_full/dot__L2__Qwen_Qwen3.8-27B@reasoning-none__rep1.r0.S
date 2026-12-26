	.text
	.globl dot
	.type dot, @function
dot:
	# System V x86-64:
	# rdi = n
	# rsi = x
	# rdx = y
	# Return in xmm0
	
	# Handle edge case: if n <= 0, return 0 (problem says n >= 1, but safe)
	cmpq	$0, %rdi
	jle	.Lreturn_zero
	
	# Load n into rcx for loop counter
	movq	%rdi, %rcx
	
	# Load pointers
	movq	%rsi, %rax		# rax -> x
	movq	%rdx, %rbx		# rbx -> y
	
	# Initialize sum to 0.0
	pxor	%xmm0, %xmm0
	
	# If n is odd, process one scalar element first
	testq	$1, %rcx
	jne	.Lodd_first
	
	# n is even, go directly to even loop
	jmp	.Leven_loop_check
	
.Lodd_first:
	# Process one double
	movsd	(%rax), %xmm1
	movsd	(%rbx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rax
	addq	$8, %rbx
	decq	%rcx
	
.Leven_loop_check:
	# Check if we have at least 2 elements left
	cmpq	$2, %rcx
	jb	.Lfinish_up		# if less than 2, go to finish (will be 0 remaining)
	
.Leven_loop_body:
	# Load 2 doubles from x
	movupd	(%rax), %xmm1
	# Load 2 doubles from y
	movupd	(%rbx), %xmm2
	# Multiply element-wise
	mulpd	%xmm2, %xmm1
	# Add element-wise to sum
	addpd	%xmm1, %xmm0
	# Advance pointers
	addq	$16, %rax
	addq	$16, %rbx
	# Decrement counter by 2
	subq	$2, %rcx
	# Continue loop if rcx >= 2
	cmpq	$2, %rcx
	jge	.Leven_loop_body
	
.Lfinish_up:
	# Horizontally sum the two doubles in xmm0
	# xmm0 contains [a, b] where we need a + b
	# Move the upper double and add
	movlhps	%xmm0, %xmm1	# xmm1 = [b, b] (low from high)
	addsd	%xmm1, %xmm0	# xmm0 = [a + b, ...]
	
	# Return result in xmm0
	ret
	
.Lreturn_zero:
	pxor	%xmm0, %xmm0
	ret
	
	.size dot, .-dot
