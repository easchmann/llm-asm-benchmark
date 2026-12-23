	.text
	.globl popcount
	.type popcount, @function
popcount:
	# System V: rdi = n, rsi = a, rdx = counts
	# n is in rdi, a is in rsi, counts is in rdx
	
	# Save callee-saved registers
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	
	movq %rdi, %r12  # r12 = n
	movq %rsi, %r13  # r13 = a pointer
	movq %rdx, %r14  # r14 = counts pointer
	
	# If n == 0, just return (though problem says n >= 1)
	testq $1, %r12
	jz .Ldone  # If n is even, we'll handle in pairs
	
	# We'll process using a loop.
	# Let's use a simple approach: iterate through all elements.
	# For each element, compute popcount and store.
	
	# Let's use a counter
	movq %r12, %rcx  # rcx = i (index)
	
.Lloop:
	# Load a[i]
	movq (%r13,%rcx,8), %rax
	
	# Count bits in %rax
	# Use BMI2 popcnt if available? Let's use a portable approach.
	# Actually, let's use the standard bit-hack popcount.
	movq %rax, %rbx
	
	# Standard popcount algorithm:
	# x = (x & 0x5555555555555555) + ((x >> 1) & 0x5555555555555555)
	# x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
	# x = (x & 0x0f0f0f0f0f0f0f0f) + ((x >> 4) & 0x0f0f0f0f0f0f0f0f)
	# x = (x + (x >> 8)) & 0x0101010101010101
	# result = (x * 0x0101010101010101) >> 56
	
	andq $0x5555555555555555, %rbx
	movq %rax, %r15
	shrq $1, %r15
	andq $0x5555555555555555, %r15
	addq %r15, %rbx
	
	movq %rax, %r15
	shrq $2, %r15
	andq $0x3333333333333333, %r15
	andq $0x3333333333333333, %rbx
	addq %r15, %rbx
	
	movq %rax, %r15
	shrq $4, %r15
	andq $0x0f0f0f0f0f0f0f0f, %r15
	andq $0x0f0f0f0f0f0f0f0f, %rbx
	addq %r15, %rbx
	
	movq %rbx, %r15
	shrq $8, %r15
	addq %r15, %rbx
	andq $0x0101010101010101, %rbx
	mulq $0x0101010101010101, %rbx
	shrq $56, %rbx
	movq %rbx, %r15
	
	# Store to counts[i]
	movq %r15, (%r14,%rcx,8)
	
	# Increment
	incq %rcx
	cmpq %r12, %rcx
	jne .Lloop
	
.Ldone:
	# Restore registers
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbp
	popl %rbx
	ret
	.size popcount, .-popcount
