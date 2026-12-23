	.text
	.globl popcount
	.type popcount, @function

popcount:
	# Arguments:
	# %rdi = n
	# %rsi = a
	# %rdx = counts

	# Check if n == 0 (though spec says n >= 1, good practice)
	cmp $0, %rdi
	je .L_done

.L_loop:
	# Load current element
	movq (%rsi), %rax

	# Compute popcount of %rax
	# Standard 64-bit popcount algorithm
	# Step 1: 0x5555... mask
	movq %rax, %rcx
	shrq $1, %rcx
	andq $0x5555555555555555, %rcx
	subq %rcx, %rax

	# Step 2: 0x3333... mask
	movq %rax, %rcx
	andq $0x3333333333333333, %rcx
	shrq $2, %rax
	andq $0x3333333333333333, %rax
	addq %rcx, %rax

	# Step 3: 0x0f0f... mask
	movq %rax, %rcx
	shrq $4, %rcx
	addq %rcx, %rax
	andq $0x0f0f0f0f0f0f0f0f, %rax

	# Step 4: Multiply by magic number and shift to get total
	# Multiply by 0x0101010101010101 sums all nibbles into the top byte
	movq $0x0101010101010101, %rcx
	imulq %rcx, %rax
	shrq $56, %rax

	# Store result
	movq %rax, (%rdx)

	# Advance pointers
	addq $8, %rsi
	addq $8, %rdx

	# Decrement counter
	decq %rdi
	jne .L_loop

.L_done:
	ret

	.size popcount, .-popcount
