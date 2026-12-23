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
	
	movq %r12, %rcx  # rcx = i (index/counter)
	
.Lloop:
	# Load a[i]
	movq (%r13,%rcx,8), %rax
	
	# Count bits in %rax using standard bit-hack popcount
	movq %rax, %rbx
	
	# Step 1: Count pairs
	andq $0x5555555555555555, %rbx
	movq %rax, %r15
	shrq $1, %r15
	andq $0x5555555555555555, %r15
	addq %r15, %rbx
	
	# Step 2: Count quads
	andq $0x3333333333333333, %rbx
	movq %rax, %r15
	shrq $2, %r15
	andq $0x3333333333333333, %r15
	addq %r15, %rbx
	
	# Step 3: Count nibbles
	andq $0x0f0f0f0f0f0f0f0f, %rbx
	movq %rax, %r15
	shrq $4, %r15
	andq $0x0f0f0f0f0f0f0f0f, %r15
	addq %r15, %rbx
	
	# Step 4: Sum bytes
	movq %rbx, %r15
	shrq $8, %r15
	addq %r15, %rbx
	andq $0x0101010101010101, %rbx
	
	# Step 5: Sum all bytes into top byte
	mulq $0x0101010101010101, %rax
	shrq $56, %rax
	
	# Store to counts[i]
	movq %rax, (%r14,%rcx,8)
	
	# Increment and check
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
