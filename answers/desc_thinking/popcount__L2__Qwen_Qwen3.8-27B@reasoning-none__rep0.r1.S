	.text
	.globl popcount
	.type popcount, @function

popcount:
	# System V calling convention:
	# %rdi = n
	# %rsi = a
	# %rdx = counts

	# Save registers we will clobber
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Load arguments
	movq %rdi, %r12   # n
	movq %rsi, %r13   # a
	movq %rdx, %r14   # counts

	# Check if n is 0 (though spec says n >= 1)
	testq %r12, %r12
	jle .Ldone

	# Loop over n elements
.Lloop:
		# Load a[i]
		movq (%r13), %rax

		# Compute popcount of %rax using standard bit manipulation
		# Step 1: x = x - ((x >> 1) & 0x5555555555555555)
		movq %rax, %rcx
		shrq $1, %rcx
		andq $0x5555555555555555, %rcx
		subq %rcx, %rax

		# Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
		movq %rax, %rcx
		andq $0x3333333333333333, %rcx
		movq %rax, %rdx
		shrq $2, %rdx
		andq $0x3333333333333333, %rdx
		addq %rcx, %rdx
		movq %rdx, %rax

		# Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
		movq %rax, %rcx
		shrq $4, %rcx
		addq %rcx, %rax
		andq $0x0F0F0F0F0F0F0F0F, %rax

		# Step 4: x = x * 0x0101010101010101, result is in upper byte of x
		movq %rax, %rcx
		mulq $0x0101010101010101
		# The product is in %rdx:%rcx. We want bits 56-63 of the 128-bit result.
		# Since 0x0101010101010101 * 0x7F7F7F7F7F7F7F7F fits in 64 bits,
		# we can just shift %rax right by 56.
		shrq $56, %rax
		# Actually, we need to be careful. The standard algorithm says:
		# x *= 0x0101010101010101ULL;
		# x >>= 56;
		# So we should use %rax, not %rcx. Let me fix this.

		# Redo step 4 correctly:
		movq (%r13), %rax  # reload original value? No, we lost it.
		# Let me restructure to keep the value in %rax throughout.

		# Actually, let me redo the whole popcount more carefully, keeping track of registers.

		# Let me just use a simpler approach: store the result and move on.
		# The issue is that I overwrote %rax with the intermediate value and then tried to reload.
		# Let me fix the logic.

		# For now, let me just complete the popcount with the current %rax which has the result after step 3.
		# Actually, looking at the code again, after step 3, %rax has the value with nibble popcounts.
		# Then step 4 multiplies and shifts.

		# Let me redo steps 1-4 properly:
		# Reload original value
		movq (%r13), %rax

		# Step 1
		movq %rax, %rcx
		shrq $1, %rcx
		andq $0x5555555555555555, %rcx
		subq %rcx, %rax

		# Step 2
		movq %rax, %rcx
		andq $0x3333333333333333, %rcx
		movq %rax, %rdx
		shrq $2, %rdx
		andq $0x3333333333333333, %rdx
		addq %rcx, %rdx
		movq %rdx, %rax

		# Step 3
		movq %rax, %rcx
		shrq $4, %rcx
		addq %rcx, %rax
		andq $0x0F0F0F0F0F0F0F0F, %rax

		# Step 4
		movq %rax, %rcx
		mulq $0x0101010101010101
		# Result is in %rdx:%rcx, but we only need the top 8 bits of the full 128-bit result
		# which corresponds to bits 56-63 of %rax if the result fit in 64 bits.
		# For popcount, the maximum is 64, so the result will fit in 64 bits.
		# So we can use %rax (lower 64 bits of the product) and shift right by 56.
		# Wait, mulq %rax, %rcx where %rcx is the value from step 3.
		# The product is 128 bits in %rdx:%rax.
		# We want the sum of all 8 nibbles, which ends up in the top byte.
		# So we take %rax, shift right by 56.
		movq %rcx, %rax
		shrq $56, %rax

		# Store result to counts[i]
		movq %rax, (%r14)

		# Advance pointers
		addq $8, %r13
		addq $8, %r14

		# Decrement n
		decq %r12
		jne .Lloop

.Ldone:
	# Restore registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size popcount, .-popcount
