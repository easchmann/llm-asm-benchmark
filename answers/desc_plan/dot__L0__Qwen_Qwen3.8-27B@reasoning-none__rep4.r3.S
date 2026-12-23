	.text
	.globl dot
	.type dot, @function

dot:
	# Arguments:
	# rdi = n
	# rsi = x
	# rdx = y

	# Initialize accumulator to 0.0
	xorpd   %xmm0, %xmm0

	# If n == 0, return 0.0 (though n >= 1 per spec)
	testq   %rdi, %rdi
	jz      .Lfinish

	# Set up counter
	movq    %rdi, %rax

	# Check if we can enter the vector loop (need at least 2 elements)
	cmpq    $2, %rax
	jb      .Lscalar_remainder

.Lvector_loop:
	# Load 2 doubles from x
	movupd  (%rsi), %xmm1
	# Load 2 doubles from y
	movupd  (%rdx), %xmm2
	# Element-wise multiply
	mulpd   %xmm2, %xmm1
	# Accumulate
	addpd   %xmm1, %xmm0

	# Advance pointers by 2 doubles (16 bytes)
	addq    $16, %rsi
	addq    $16, %rdx

	# Decrement counter by 2
	subq    $2, %rax

	# Check if we have at least 2 more elements
	cmpq    $2, %rax
	jae     .Lvector_loop

.Lscalar_remainder:
	# Check if there is 1 element left
	testq   %rax, %rax
	jz      .Lfinish

	# Load 1 double from x
	movsd   (%rsi), %xmm1
	# Load 1 double from y
	movsd   (%rdx), %xmm2
	# Multiply
	mulsd   %xmm2, %xmm1
	# Add to accumulator (low lane)
	addsd   %xmm1, %xmm0

.Lfinish:
	# Combine the two lanes of xmm0
	# Use movhlps to move the high double from xmm0 to the low double of xmm1
	movhlps %xmm0, %xmm1
	# Add high lane to low lane
	addsd   %xmm1, %xmm0

	# Result is in xmm0 (low double)
	ret

	.size dot, .-dot
