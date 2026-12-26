	.text
	.globl dot
	.type dot, @function

dot:
	# rdi = n
	# rsi = x (pointer to double array)
	# rdx = y (pointer to double array)
	# Return value in xmm0
	
	# Handle n == 0 case (though problem says n >= 1)
	test	%rdi, %rdi
	jz	.L_return_zero
	
	# Initialize sum to 0.0
	xorpd	%xmm0, %xmm0
	
	# Check if we can do AVX2 (2 doubles at a time)
	cmp	$1, %rdi
	je	.L_single
	
	# Use AVX2 for pairs of doubles
	xor	%rax, %rax		# counter = 0
	xorpd	%xmm1, %xmm1	# accumulator for second pair
	
.L_loop_avx2:
	# Check if we have at least 2 more elements
	lea	(%rax, %rax), %rcx	# rcx = rax * 2 (for 2 doubles)
	add	$2, %rcx
	cmp	%rcx, %rdi
	jl	.L_remaining
	
	# Load x[rax] and x[rax+1]
	movupd	(%rsi, %rax, 8), %xmm2
	# Load y[rax] and y[rax+1]
	movupd	(%rdx, %rax, 8), %xmm3
	
	# Multiply and add
	mulpd	%xmm3, %xmm2
	addpd	%xmm2, %xmm0
	
	add	$2, %rax
	jmp	.L_loop_avx2
	
.L_remaining:
	# Handle remaining single element if n is odd
	cmp	%rax, %rdi
	je	.L_finish
	
.L_single:
	# Process one element
	movsd	(%rsi, %rax, 8), %xmm2
	movsd	(%rdx, %rax, 8), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	
.L_finish:
	ret
	
.L_return_zero:
	xorpd	%xmm0, %xmm0
	ret
	
	.size dot, .-dot
