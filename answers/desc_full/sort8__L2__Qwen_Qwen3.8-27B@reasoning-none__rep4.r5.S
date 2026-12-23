	.text
	.globl sort8
	.type sort8, @function

sort8:
	# void sort8(long n, long *a)
	# System V: rdi = n, rsi = a
	# n is a positive multiple of 8
	# For each block of 8, sort the 8 elements in place.

	# Save callee-saved registers
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rdi, %r8         # r8 = n
	movq    %rsi, %rbx        # rbx = a

.Lloop:
	# Process one block of 8 elements at rbx
	# Load 8 longs into r9, r10, r11, r12, r13, r14, r15, rax
	movq    0(%rbx),  %r9
	movq    8(%rbx),  %r10
	movq    16(%rbx), %r11
	movq    24(%rbx), %r12
	movq    32(%rbx), %r13
	movq    40(%rbx), %r14
	movq    48(%rbx), %r15
	movq    56(%rbx), %rax

	# Sort 8 elements using a sorting network (0-1 principle, optimal for 8 elements)
	# Comparators: (a,b) means compare-exchange so that a <= b
	# Network: (0,1)(2,3)(4,5)(6,7)(0,2)(1,3)(4,6)(5,7)(1,5)(0,4)(2,6)(3,7)(1,3)(5,7)(2,4)(6,7)

	# (0,1): r9, r10
	cmpq    %r9, %r10
	cmovgeq %r10, %r9    # if r10 >= r9, r9 = r10
	cmovgeq %r9, %r10    # if r10 >= r9, r10 = r9

	# (2,3): r11, r12
	cmpq    %r11, %r12
	cmovgeq %r12, %r11   # if r12 >= r11, r11 = r12
	cmovgeq %r11, %r12   # if r12 >= r11, r12 = r11

	# (4,5): r13, r14
	cmpq    %r13, %r14
	cmovgeq %r14, %r13   # if r14 >= r13, r13 = r14
	cmovgeq %r13, %r14   # if r14 >= r13, r14 = r13

	# (6,7): r15, rax
	cmpq    %r15, %rax
	cmovgeq %rax, %r15   # if rax >= r15, r15 = rax
	cmovgeq %r15, %rax   # if rax >= r15, rax = r15

	# (0,2): r9, r11
	cmpq    %r9, %r11
	cmovgeq %r11, %r9    # if r11 >= r9, r9 = r11
	cmovgeq %r9, %r11    # if r11 >= r9, r11 = r9

	# (1,3): r10, r12
	cmpq    %r10, %r12
	cmovgeq %r12, %r10   # if r12 >= r10, r10 = r12
	cmovgeq %r10, %r12   # if r12 >= r10, r12 = r10

	# (4,6): r13, r15
	cmpq    %r13, %r15
	cmovgeq %r15, %r13   # if r15 >= r13, r13 = r15
	cmovgeq %r13, %r15   # if r15 >= r13, r15 = r13

	# (5,7): r14, rax
	cmpq    %r14, %rax
	cmovgeq %rax, %r14   # if rax >= r14, r14 = rax
	cmovgeq %r14, %rax   # if rax >= r14, rax = r14

	# (1,5): r10, r14
	cmpq    %r10, %r14
	cmovgeq %r14, %r10   # if r14 >= r10, r10 = r14
	cmovgeq %r10, %r14   # if r14 >= r10, r14 = r10

	# (0,4): r9, r13
	cmpq    %r9, %r13
	cmovgeq %r13, %r9    # if r13 >= r9, r9 = r13
	cmovgeq %r9, %r13    # if r13 >= r9, r13 = r9

	# (2,6): r11, r15
	cmpq    %r11, %r15
	cmovgeq %r15, %r11   # if r15 >= r11, r11 = r15
	cmovgeq %r11, %r15   # if r15 >= r11, r15 = r11

	# (3,7): r12, rax
	cmpq    %r12, %rax
	cmovgeq %rax, %r12   # if rax >= r12, r12 = rax
	cmovgeq %r12, %rax   # if rax >= r12, rax = r12

	# (1,3): r10, r12
	cmpq    %r10, %r12
	cmovgeq %r12, %r10   # if r12 >= r10, r10 = r12
	cmovgeq %r10, %r12   # if r12 >= r10, r12 = r10

	# (5,7): r14, rax
	cmpq    %r14, %rax
	cmovgeq %rax, %r14   # if rax >= r14, r14 = rax
	cmovgeq %r14, %rax   # if rax >= r14, rax = r14

	# (2,4): r11, r13
	cmpq    %r11, %r13
	cmovgeq %r13, %r11   # if r13 >= r11, r11 = r13
	cmovgeq %r11, %r13   # if r13 >= r11, r13 = r11

	# (6,7): r15, rax
	cmpq    %r15, %rax
	cmovgeq %rax, %r15   # if rax >= r15, r15 = rax
	cmovgeq %r15, %rax   # if rax >= r15, rax = r15

	# Store back
	movq    %r9,  0(%rbx)
	movq    %r10, 8(%rbx)
	movq    %r11, 16(%rbx)
	movq    %r12, 24(%rbx)
	movq    %r13, 32(%rbx)
	movq    %r14, 40(%rbx)
	movq    %r15, 48(%rbx)
	movq    %rax, 56(%rbx)

	# Advance to next block
	addq    $64, %rbx
	subq    $8, %r8
	jne     .Lloop

	# Pop callee-saved registers
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx

	ret
	.size sort8, .-sort8
