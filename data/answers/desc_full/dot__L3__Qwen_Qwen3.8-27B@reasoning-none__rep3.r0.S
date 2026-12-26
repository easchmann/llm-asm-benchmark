	.text
	.globl dot
	.type dot, @function

dot:
	# Arguments (System V AMD64 ABI):
	# %rdi = n (long)
	# %rsi = x (const double *)
	# %rdx = y (const double *)
	# Return value in %xmm0

	# Load n
	movq %rdi, %rcx        # %rcx = n (loop counter)

	# Check if n is 0 (though spec says n >= 1, handle gracefully)
	cmpq $0, %rcx
	jle .done              # if n <= 0, return 0.0

	# Initialize accumulator to 0.0
	pxor %xmm0, %xmm0     # %xmm0 = 0.0 (this will be the scalar accumulator)

	# For simplicity and correctness with arbitrary n,
	# we can use a simple loop. Let's process 8 doubles at a time using AVX2 (yperm + mul + add).
	# Actually, let's use a simpler approach: process one double at a time, or use SSE2 for 2 at a time.
	# Given the requirements allow SSE2, AVX, AVX2, let's use AVX2 for efficiency.
	# We'll handle the tail (n % 8) first, then process the main loop in chunks of 8.

	# Let's restructure:
	# 1. Handle tail elements (n mod 8)
	# 2. Process main body in chunks of 8 doubles (64 bytes)

	# Calculate number of 8-double chunks
	movq %rcx, %rax
	movq %rax, %r8
	shrq $3, %r8           # %r8 = n / 8 (number of full chunks of 8)
	andq $7, %rcx          # %rcx = n % 8 (number of remaining elements)

	# First, process the tail (last rcx elements)
	# These are at x + (n - rcx) * 8 and y + (n - rcx) * 8
	# But it's easier to just iterate over all n elements one by one, or use a simpler vectorized approach.

	# Actually, let me use a cleaner approach:
	# Use AVX2 to load 8 doubles at a time from x and y, multiply, and accumulate.
	# We need to be careful about the order of accumulation for correctness, but for this problem,
	# any order should be acceptable as long as we compute the sum of products.

	# Let me restart with a simpler, more straightforward approach:
	# Process elements from the end first (tail), then process chunks of 8 from the beginning.

	# Actually, the simplest correct approach:
	# Loop through all n elements, one at a time, using scalar multiply and add.
	# This is simple but slow. Let's use SSE2 to process 2 at a time.

	# Let me try a different approach: use AVX2 for 8 doubles at a time.
	# We'll process from the end for the tail, then from the beginning for the main body.

	# Reset: let's use a simple scalar loop for clarity and correctness.
	# Given the constraints, a scalar loop is acceptable.

	# Clear the accumulator
	pxor %xmm0, %xmm0

	# Loop: process each element
	# We need to iterate n times.
	# Use a counter in %rcx = n
	movq %rdi, %rcx
	jmp .loop_test

.loop_body:
	# Load x[i] and y[i]
	movsd (%rsi), %xmm1
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	# Advance pointers
	addq $8, %rsi
	addq $8, %rdx

.loop_test:
	decq %rcx
	jne .loop_body

	movap %xmm0, %xmm0   # no-op, just to mark end
	jmp .done

.done:
	ret

	.size dot, .-dot
