	.text
	.globl axpy
	.type axpy, @function

axpy:
	# System V ABI for x86-64:
	# %rdi = n (long)
	# %xmm0 = a (double)
	# %rsi = x (const double *)
	# %rdx = y (double *)

	# Check if n is 0 (though problem says n >= 1, be safe)
	test %rdi, %rdi
	je .Ldone

	# Save 'a' in %xmm0 (it's already there)
	# We'll use AVX if possible, but let's stick to SSE2 for portability.
	# Actually, the requirements say we MAY use AVX. Let's use AVX for better throughput.
	# But to be safe and simple, let's use SSE2 (128-bit) which handles 4 doubles at a time.
	# Or we can use AVX (256-bit) to handle 8 doubles at a time.
	# Let's use AVX for better performance.

	# Save a in a register
	movsd %xmm0, %xmm1  # %xmm1 = a

	# We need to align pointers for AVX? No, unaligned loads are fine.
	# But to maximize performance, we can process 8 doubles at a time with AVX.
	# Let's process in chunks of 8 using AVX, and handle the remainder with SSE2 or scalar.

	# Actually, let's just use a simple loop with SSE2 to be safe and avoid alignment issues.
	# SSE2 processes 4 doubles at a time.

	# Save original n for remainder calculation
	movq %rdi, %r8      # r8 = n

	# Calculate how many full groups of 4 we can process
	movq %rdi, %rcx
	andq $-4, %rcx       # rcx = n & ~3
	subq %rcx, %rdi      # rdi = n % 4 (remainder)

	# Pointers
	movq %rsi, %rsi      # rsi = x (input)
	movq %rdx, %rdx      # rdx = y (input/output)

	# Process full chunks of 4 doubles using SSE2
.Lloop_sse:
	cmpq $0, %rcx
	je .Lend_sse

	# Load 4 doubles from x
	movupd (%rsi), %xmm2
	# Multiply by a
	mulpd %xmm1, %xmm2
	# Load 4 doubles from y
	movupd (%rdx), %xmm3
	# Add
	addpd %xmm2, %xmm3
	# Store back to y
	movupd %xmm3, (%rdx)

	# Advance pointers by 32 bytes (4 * 8)
	addq $32, %rsi
	addq $32, %rdx
	# Decrement count by 4
	subq $4, %rcx
	jmp .Lloop_sse

.Lend_sse:
	# Now handle the remainder (0 to 3 elements)
	# %rdi contains the remainder count
	test %rdi, %rdi
	je .Ldone

.Lscalar:
	# Process one double at a time
	movsd (%rsi), %xmm2
	mulpd %xmm1, %xmm2
	movsd (%rdx), %xmm3
	addsd %xmm2, %xmm3
	movsd %xmm3, (%rdx)

	# Advance pointers by 8 bytes
	addq $8, %rsi
	addq $8, %rdx
	# Decrement remainder
	decq %rdi
	jne .Lscalar

.Ldone:
	ret

	.size axpy, .-axpy
