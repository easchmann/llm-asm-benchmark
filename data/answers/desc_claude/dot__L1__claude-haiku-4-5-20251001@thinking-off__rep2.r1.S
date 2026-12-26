	.text
	.globl dot
	.type dot, @function

dot:
	# rdi = n (number of elements)
	# rsi = x (pointer to double array)
	# rdx = y (pointer to double array)
	# Return value in xmm0
	
	# Initialize sum to 0.0
	xorpd	%xmm0, %xmm0
	
	# Initialize counter
	xor	%rax, %rax
	
	# Check if n < 2, handle single element case
	cmp	$2, %rdi
	jl	.L_single_loop
	
	# Process pairs of elements
.L_pair_loop:
	# Check if we have at least 2 more elements
	cmp	$2, %rdi
	jl	.L_single_loop
	
	# Load two doubles from x
	movupd	(%rsi, %rax, 8), %xmm1
	# Load two doubles from y
	movupd	(%rdx, %rax, 8), %xmm2
	
	# Multiply elementwise
	mulpd	%xmm2, %xmm1
	
	# Add to accumulator
	addpd	%xmm1, %xmm0
	
	# Increment counter by 2
	add	$2, %rax
	
	# Decrement remaining count by 2
	sub	$2, %rdi
	
	# Continue loop if we have at least 2 elements left
	cmp	$2, %rdi
	jge	.L_pair_loop
	
	# Handle remaining single element if n was odd
.L_single_loop:
	cmp	$0, %rdi
	je	.L_done
	
	# Load single double from x
	movsd	(%rsi, %rax, 8), %xmm1
	# Load single double from y
	movsd	(%rdx, %rax, 8), %xmm2
	
	# Multiply
	mulsd	%xmm2, %xmm1
	
	# Add to accumulator (using addsd to add to lower 64 bits)
	addsd	%xmm1, %xmm0
	
.L_done:
	ret
	
	.size dot, .-dot
