	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# Arguments: rdi = n, rsi = x (pointer to array of doubles)
	# We use rcx for n counter, rdx for pointer
	# xmm0 as accumulator, xmm1 as temp

	movq %rdi, %rcx
	movq %rsi, %rdx

	# Zero the accumulator
	pxor %xmm0, %xmm0

.Lmain_loop:
	# Check if we can process at least 2 more elements
	cmpq $2, %rcx
	jb .Lscalar_tail

	# Load 2 doubles (16 bytes) from current pointer
	movupd (%rdx), %xmm1
	# Square both elements
	mulpd %xmm1, %xmm1
	# Add to accumulator
	addpd %xmm1, %xmm0
	# Advance pointer by 16 bytes (2 * 8)
	addq $16, %rdx
	# Decrement count by 2
	subq $2, %rcx
	jmp .Lmain_loop

.Lscalar_tail:
	# Handle the remaining single element if n == 1
	testq %rcx, %rcx
	jz .Lfinalize

	# Load 1 double
	movsd (%rdx), %xmm1
	# Square it
	mulsd %xmm1, %xmm1
	# Add to accumulator
	addsd %xmm1, %xmm0

.Lfinalize:
	# Compute square root of the sum
	sqrtsd %xmm0, %xmm0

	# Result is in xmm0, which is the return register for double
	ret

	.size nrm2, .-nrm2
