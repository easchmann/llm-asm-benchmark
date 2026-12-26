	.text
	.globl popcount
	.type popcount, @function
popcount:
	# Function signature:
	# void popcount(long n, const unsigned long *a, long *counts)
	# System V AMD64:
	#   %rdi = n
	#   %rsi = a
	#   %rdx = counts
	#
	# counts[i] = popcount(a[i]) for i in 0..n-1

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12		# r12 = n
	movq %rsi, %r13		# r13 = a (input pointer)
	movq %rdx, %r14		# r14 = counts (output pointer)

	# Loop counter
	movq $0, %r15		# r15 = i

.Lloop:
	cmpq %r15, %r12
	jge .Ldone

	# Load a[i]
	movq (%r13,%r15,8), %rax

	# Compute popcount of %rax using classic 6-step method

	# Step 1: x = x - ((x >> 1) & 0x5555555555555555)
	movq %rax, %rbx
	shrq $1, %rbx
	andq $0x5555555555555555, %rbx
	subq %rbx, %rax

	# Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
	movq %rax, %rbx
	andq $0x3333333333333333, %rbx
	shrq $2, %rax
	andq $0x3333333333333333, %rax
	addq %rax, %rbx
	movq %rbx, %rax

	# Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
	movq %rax, %rbx
	shrq $4, %rbx
	addq %rbx, %rax
	andq $0x0F0F0F0F0F0F0F0F, %rax

	# Step 4: x = x + (x >> 8)
	movq %rax, %rbx
	shrq $8, %rbx
	addq %rbx, %rax

	# Step 5: x = x + (x >> 16)
	movq %rax, %rbx
	shrq $16, %rbx
	addq %rbx, %rax

	# Step 6: x = x + (x >> 32)
	movq %rax, %rbx
	shrq $32, %rbx
	addq %rbx, %rax

	# Step 7: result = x & 0x3F
	andq $0x3F, %rax

	# Store to counts[i]
	movq %rax, (%r14,%r15,8)

	# Increment i
	incl %r15
	jmp .Lloop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size popcount, .-popcount
