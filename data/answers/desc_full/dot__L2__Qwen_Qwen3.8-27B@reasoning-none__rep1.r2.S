	.text
	.globl dot
	.type dot, @function
dot:
	# System V x86-64:
	# rdi = n
	# rsi = x
	# rdx = y
	# Return in xmm0
	# All caller-saved registers can be clobbered
	
	# Handle edge case: if n <= 0, return 0
	cmpq	$0, %rdi
	jle	.Lreturn_zero
	
	# Initialize sum to 0.0
	pxor	%xmm0, %xmm0
	
	# If n is odd, process one scalar element first
	testq	$1, %rdi
	jne	.Lodd_first
	
	# n is even, go directly to even loop
	jmp	.Leven_loop_check
	
.Lodd_first:
	# Process one double
	movsd	(%rsi), %xmm1
	movsd	(%rdx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	
.Leven_loop_check:
	# Check if we have at least 2 elements left
	cmpq	$2, %rdi
	jb	.Lfinish_up		# if less than 2, go to finish
	
.Leven_loop_body:
	# Load 2 doubles from x
	movupd	(%rsi), %xmm1
	# Load 2 doubles from y
	movupd	(%rdx), %xmm2
	# Multiply element-wise
	mulpd	%xmm2, %xmm1
	# Add element-wise to sum
	addpd	%xmm1, %xmm0
	# Advance pointers
	addq	$16, %rsi
	addq	$16, %rdx
	# Decrement counter by 2
	subq	$2, %rdi
	# Continue loop if rdi >= 2
	cmpq	$2, %rdi
	jge	.Leven_loop_body
	
.Lfinish_up:
	# Horizontally sum the two doubles in xmm0
	# xmm0 contains [lo, hi] where we need lo + hi
	# Shuffle to get hi into lo position
	shufps	$1, %xmm0, %xmm0
	addpd	%xmm0, %xmm0
	# Now xmm0[0] has the sum
	
	# Return result in xmm0
	ret
	
.Lreturn_zero:
	pxor	%xmm0, %xmm0
	ret
	
	.size dot, .-dot
