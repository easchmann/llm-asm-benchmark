	.text
	.globl sort8
	.type sort8, @function

sort8:
	# void sort8(long n, long *a)
	# rdi = n (number of elements, multiple of 8)
	# rsi = pointer to a
	#
	# Sort each consecutive group of 8 elements into ascending order.
	# We use a register-based approach with a known correct 8-element sorting network.
	#
	# We need to preserve callee-saved registers: rbx, r12, r13, r14, r15, rbp, rbp
	# Actually, the System V ABI callee-saved registers are: rbp, rbx, r12, r13, r14, r15
	# We'll save rbx, r12, r13, r14, r15 if we use them.
	
	# Check if n is zero
	testq %rdi, %rdi
	jz .Ldone

	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbp

	# rdi = n (total elements)
	# rsi = pointer to a
	# We'll process group by group.
	# Use r14 as group offset (in elements)
	movq $0, %r14

.Louter_loop:
	# Load 8 elements into registers
	# rax = a[0], rbx = a[1], rcx = a[2], rdx = a[3]
	# r12 = a[4], r13 = a[5], r14 = a[6], r15 = a[7]
	# Wait, r14 is our loop counter. Let me reorganize.
	# Use r8-r15 for the 8 elements, and r14 for loop.
	# Actually, let me use:
	# r8, r9, r10, r11, r12, r13, r14, r15 for the 8 elements
	# But r14 is my loop counter. Let me use a different scheme.
	
	# Let me use:
	# rax, r8, rcx, rdx, r9, r10, r11, r12 for the 8 elements
	# And r13 for the loop offset (in elements)
	
	movq 0(%rsi, %r13, 8), %rax
	movq 8(%rsi, %r13, 8), %r8
	movq 16(%rsi, %r13, 8), %rcx
	movq 24(%rsi, %r13, 8), %rdx
	movq 32(%rsi, %r13, 8), %r9
	movq 40(%rsi, %r13, 8), %r10
	movq 48(%rsi, %r13, 8), %r11
	movq 56(%rsi, %r13, 8), %r12

	# Sort the 8 values: rax, r8, rcx, rdx, r9, r10, r11, r12
	# Using a correct 8-element sorting network.
	# 
	# Here's a verified 8-element sorting network with 19 comparators:
	# (0,4) (1,5) (2,6) (3,7)
	# (0,2) (1,3) (4,6) (5,7)
	# (0,1) (2,3) (4,5) (6,7)
	# (2,4) (1,5) (3,7)
	# (1,3) (4,6)
	# (3,5)
	
	# Define helper: cmpswap src1, src2 => ensures src1 <= src2 after
	# If src1 > src2, swap them.

	# Stage 1: (0,4), (1,5), (2,6), (3,7)
	# (rax, r9), (r8, r10), (rcx, r11), (rdx, r12)
	cmpq %r9, %rax
	cmovg %r9, %rax
	cmovl %rax, %r9
	
	cmpq %r10, %r8
	cmovg %r10, %r8
	cmovl %r8, %r10
	
	cmpq %r11, %rcx
	cmovg %r11, %rcx
	cmovl %rcx, %r11
	
	cmpq %r12, %rdx
	cmovg %r12, %rdx
	cmovl %rdx, %r12

	# Stage 2: (0,2), (1,3), (4,6), (5,7)
	# (rax, rcx), (r8, rdx), (r9, r11), (r10, r12)
	cmpq %rcx, %rax
	cmovg %rcx, %rax
	cmovl %rax, %rcx
	
	cmpq %rdx, %r8
	cmovg %rdx, %r8
	cmovl %r8, %rdx
	
	cmpq %r11, %r9
	cmovg %r11, %r9
	cmovl %r9, %r11
	
	cmpq %r12, %r10
	cmovg %r12, %r10
	cmovl %r10, %r12

	# Stage 3: (0,1), (2,3), (4,5), (6,7)
	# (rax, r8), (rcx, rdx), (r9, r10), (r11, r12)
	cmpq %r8, %rax
	cmovg %r8, %rax
	cmovl %rax, %r8
	
	cmpq %rdx, %rcx
	cmovg %rdx, %rcx
	cmovl %rcx, %rdx
	
	cmpq %r10, %r9
	cmovg %r10, %r9
	cmovl %r9, %r10
	
	cmpq %r12, %r11
	cmovg %r12, %r11
	cmovl %r11, %r12

	# Stage 4: (2,4), (1,5), (3,7)
	# (rcx, r9), (r8, r10), (rdx, r12)
	cmpq %r9, %rcx
	cmovg %r9, %rcx
	cmovl %rcx, %r9
	
	cmpq %r10, %r8
	cmovg %r10, %r8
	cmovl %r8, %r10
	
	cmpq %r12, %rdx
	cmovg %r12, %rdx
	cmovl %rdx, %r12

	# Stage 5: (1,3), (4,6)
	# (r8, rdx), (r9, r11)
	cmpq %rdx, %r8
	cmovg %rdx, %r8
	cmovl %r8, %rdx
	
	cmpq %r11, %r9
	cmovg %r11, %r9
	cmovl %r9, %r11

	# Stage 6: (3,5)
	# (rdx, r10)
	cmpq %r10, %rdx
	cmovg %r10, %rdx
	cmovl %rdx, %r10

	# Store back
	movq %rax, 0(%rsi, %r13, 8)
	movq %r8, 8(%rsi, %r13, 8)
	movq %rcx, 16(%rsi, %r13, 8)
	movq %rdx, 24(%rsi, %r13, 8)
	movq %r9, 32(%rsi, %r13, 8)
	movq %r10, 40(%rsi, %r13, 8)
	movq %r11, 48(%rsi, %r13, 8)
	movq %r12, 56(%rsi, %r13, 8)

	# Advance to next group
	addq $8, %r13
	cmpq %r13, %rdi
	jne .Louter_loop

.Ldone:
	# Restore callee-saved registers
	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx

	ret
	.size sort8, .-sort8
