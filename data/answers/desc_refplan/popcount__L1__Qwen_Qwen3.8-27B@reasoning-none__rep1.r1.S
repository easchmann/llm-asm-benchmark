	.section .text
	.globl popcount
	.type popcount, @function

popcount:
	# n is in rdi, a is in rsi, counts is in rdx
	# Load masks into r8, r9, r10, r11
	movq $0x5555555555555555, %r8
	movq $0x3333333333333333, %r9
	movq $0x0F0F0F0F0F0F0F0F, %r10
	movq $0x0101010101010101, %r11

.Lloop:
	# Load a[i]
	movq (%rsi), %rax

	# Step 1: v = v - ((v >> 1) & mask1)
	movq %rax, %rcx
	shrq $1, %rcx
	andq %r8, %rcx
	subq %rcx, %rax

	# Step 2: v = (v & mask2) + ((v >> 2) & mask2)
	movq %rax, %rcx
	shrq $2, %rcx
	andq %r9, %rcx
	andq %r9, %rax
	addq %rcx, %rax

	# Step 3: v = (v + (v >> 4)) & mask3
	movq %rax, %rcx
	shrq $4, %rcx
	addq %rcx, %rax
	andq %r10, %rax

	# Step 4: v = (v * 0x0101010101010101) >> 56
	# For 64-bit: multiply by 0x0101010101010101, take top byte
	movq %rax, %rcx
	imulq %r11, %rcx
	shrq $56, %rcx
	movq %rcx, %rax

	# Store to counts[i]
	movq %rax, (%rdx)

	# Advance pointers and decrement
	leaq 8(%rsi), %rsi
	leaq 8(%rdx), %rdx
	decq %rdi
	jg .Lloop

	ret
	.size popcount, .-popcount
