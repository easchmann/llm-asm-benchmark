	.text
	.globl popcount
	.type popcount, @function

popcount:
	# System V calling convention:
	# %rdi = n
	# %rsi = a
	# %rdx = counts

	# Save registers we will clobber
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14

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

		# Step 4: x = x * 0x0101010101010101, result is in upper byte
		movq %rax, %rcx
		imulq $0x0101010101010101, %rcx
		shrq $56, %rcx

		# Store result to counts[i]
		movq %rcx, (%r14)

		# Advance pointers
		addq $8, %r13
		addq $8, %r14

		# Decrement n
		decq %r12
		jne .Lloop

.Ldone:
	# Restore registers
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size popcount, .-popcount
