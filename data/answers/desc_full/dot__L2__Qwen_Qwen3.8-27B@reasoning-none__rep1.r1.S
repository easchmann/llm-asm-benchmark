	.text
	.globl dot
	.type dot, @function
dot:
	# System V x86-64:
	# rdi = n
	# rsi = x
	# rdx = y
	# Return in xmm0
	# We must preserve rbx (callee-saved)
	
	# We'll use rbx for y pointer, so we need to save/restore it
	# But actually, let me restructure to avoid using rbx entirely.
	
	# Let's use:
	# rdi = n (loop counter)
	# rsi = x pointer
	# rdx = y pointer
	# And we need to be careful: in the loop, we modify rdi, rsi, rdx
	# but those are caller-saved, so that's fine.
	# We just shouldn't use rbx, rbp, r12-r15 without saving/restoring.
	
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
	# xmm0 contains [a, b] where we need a + b
	# Move the upper double and add
	movlhps	%xmm0, %xmm1	# xmm1 = [b, b]
	addsd	%xmm1, %xmm0	# xmm0 = [a + b, ...]
	
	# Return result in xmm0
	ret
	
.Lreturn_zero:
	pxor	%xmm0, %xmm0
	ret
	
	.size dot, .-dot
