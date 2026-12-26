	.text
	.globl dot
	.type dot, @function

dot:
	# Arguments:
	# rdi = n
	# rsi = x
	# rdx = y

	# Initialize accumulator to 0.0
	xorpd   xmm0, xmm0

	# If n == 0, return 0.0 (though n >= 1 per spec)
	test    rdi, rdi
	jz      .Lfinish

	# Set up counter
	mov     rax, rdi

	# Check if we can enter the vector loop (need at least 2 elements)
	cmp     rax, 2
	jb      .Lscalar_remainder

.Lvector_loop:
	# Load 2 doubles from x
	movupd  xmm1, (rsi)
	# Load 2 doubles from y
	movupd  xmm2, (rdx)
	# Element-wise multiply
	mulpd   xmm1, xmm2
	# Accumulate
	addpd   xmm0, xmm1

	# Advance pointers by 2 doubles (16 bytes)
	add     rsi, $16
	add     rdx, $16

	# Decrement counter by 2
	sub     rax, $2

	# Check if we have at least 2 more elements
	cmp     rax, $2
	jae     .Lvector_loop

.Lscalar_remainder:
	# Check if there is 1 element left
	test    rax, rax
	jz      .Lfinish

	# Load 1 double from x
	movsd   xmm1, (rsi)
	# Load 1 double from y
	movsd   xmm2, (rdx)
	# Multiply
	mulsd   xmm1, xmm2
	# Add to accumulator (low lane)
	addsd   xmm0, xmm1

.Lfinish:
	# Combine the two lanes of xmm0
	# Move high double of xmm0 to low double of xmm1
	movhlpd xmm1, xmm0
	# Add high lane to low lane
	addsd   xmm0, xmm1

	# Result is in xmm0 (low double)
	ret

	.size dot, .-dot
