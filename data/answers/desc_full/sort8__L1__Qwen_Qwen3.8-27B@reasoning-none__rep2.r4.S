	.text
	.globl sort8
	.type sort8, @function

	# sort8(long n, long *a)
	# Sort each group of 8 consecutive 64-bit signed integers in ascending order.
	# n is a positive multiple of 8.
	# System V calling convention:
	# %rdi = n
	# %rsi = a

	# Sorting network for 8 elements (19 comparators):
	# Row 1: (0,1) (2,3) (4,5) (6,7)
	# Row 2: (0,2) (1,3) (4,6) (5,7)
	# Row 3: (0,4) (1,5) (2,6) (3,7)
	# Row 4: (1,2) (5,6)
	# Row 5: (2,4) (3,5)
	# Row 6: (2,3) (4,5)
	# Row 7: (3,4)

sort8:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# %rdi = n, %rsi = a
	movq %rdi, %r14      # r14 = n
	movq %rsi, %r13      # r13 = current pointer (a)
	movq %r14, %r15
	shrq $3, %r15        # r15 = n/8 = number of groups

.Lgroup_loop:
	cmpq $0, %r15
	je .Ldone

	# Load 8 longs into registers:
	# e0=%rax, e1=%rcx, e2=%rdx, e3=%r8, e4=%rbx, e5=%r9, e6=%r10, e7=%r11
	movq  0(%r13), %rax
	movq  8(%r13), %rcx
	movq 16(%r13), %rdx
	movq 24(%r13), %r8
	movq 32(%r13), %rbx
	movq 40(%r13), %r9
	movq 48(%r13), %r10
	movq 56(%r13), %r11

	# We need a temp register for swaps. Use %r12 as temp.
	# But we need r12 for the base pointer... let me check.
	# Actually r12 was pushed, so it's saved. We can use it.
	# Wait, we pushed r12 at the top. So r12 is free to use.

	# Helper macro: compare-swap using signed comparison
	# If a > b (signed), swap them.
	# We use cmpq b, a to set flags based on a - b
	# Then cmovg if a > b

	# (0,1): e0=%rax, e1=%rcx
	cmpq %rax, %rcx       # flags: rcx - rax
	cmovg %rax, %r12      # if rax > rcx: r12 = rax
	cmovg %rcx, %rax      # if rax > rcx: rax = rcx
	cmovg %r12, %rcx      # if rax > rcx: rcx = r12

	# (2,3): e2=%rdx, e3=%r8
	cmpq %rdx, %r8
	cmovg %rdx, %r12
	cmovg %r8, %rdx
	cmovg %r12, %r8

	# (4,5): e4=%rbx, e5=%r9
	cmpq %rbx, %r9
	cmovg %rbx, %r12
	cmovg %r9, %rbx
	cmovg %r12, %r9

	# (6,7): e6=%r10, e7=%r11
	cmpq %r10, %r11
	cmovg %r10, %r12
	cmovg %r11, %r10
	cmovg %r12, %r11

	# (0,2): e0=%rax, e2=%rdx
	cmpq %rax, %rdx
	cmovg %rax, %r12
	cmovg %rdx, %rax
	cmovg %r12, %rdx

	# (1,3): e1=%rcx, e3=%r8
	cmpq %rcx, %r8
	cmovg %rcx, %r12
	cmovg %r8, %rcx
	cmovg %r12, %r8

	# (4,6): e4=%rbx, e6=%r10
	cmpq %rbx, %r10
	cmovg %rbx, %r12
	cmovg %r10, %rbx
	cmovg %r12, %r10

	# (5,7): e5=%r9, e7=%r11
	cmpq %r9, %r11
	cmovg %r9, %r12
	cmovg %r11, %r9
	cmovg %r12, %r11

	# (0,4): e0=%rax, e4=%rbx
	cmpq %rax, %rbx
	cmovg %rax, %r12
	cmovg %rbx, %rax
	cmovg %r12, %rbx

	# (1,5): e1=%rcx, e5=%r9
	cmpq %rcx, %r9
	cmovg %rcx, %r12
	cmovg %r9, %rcx
	cmovg %r12, %r9

	# (2,6): e2=%rdx, e6=%r10
	cmpq %rdx, %r10
	cmovg %rdx, %r12
	cmovg %r10, %rdx
	cmovg %r12, %r10

	# (3,7): e3=%r8, e7=%r11
	cmpq %r8, %r11
	cmovg %r8, %r12
	cmovg %r11, %r8
	cmovg %r12, %r11

	# (1,2): e1=%rcx, e2=%rdx
	cmpq %rcx, %rdx
	cmovg %rcx, %r12
	cmovg %rdx, %rcx
	cmovg %r12, %rdx

	# (5,6): e5=%r9, e6=%r10
	cmpq %r9, %r10
	cmovg %r9, %r12
	cmovg %r10, %r9
	cmovg %r12, %r10

	# (2,4): e2=%rdx, e4=%rbx
	cmpq %rdx, %rbx
	cmovg %rdx, %r12
	cmovg %rbx, %rdx
	cmovg %r12, %rbx

	# (3,5): e3=%r8, e5=%r9
	cmpq %r8, %r9
	cmovg %r8, %r12
	cmovg %r9, %r8
	cmovg %r12, %r9

	# (2,3): e2=%rdx, e3=%r8
	cmpq %rdx, %r8
	cmovg %rdx, %r12
	cmovg %r8, %rdx
	cmovg %r12, %r8

	# (4,5): e4=%rbx, e5=%r9
	cmpq %rbx, %r9
	cmovg %rbx, %r12
	cmovg %r9, %rbx
	cmovg %r12, %r9

	# (3,4): e3=%r8, e4=%rbx
	cmpq %r8, %rbx
	cmovg %r8, %r12
	cmovg %rbx, %r8
	cmovg %r12, %rbx

	# Store back
	movq %rax,  0(%r13)
	movq %rcx,  8(%r13)
	movq %rdx, 16(%r13)
	movq %r8,  24(%r13)
	movq %rbx, 32(%r13)
	movq %r9,  40(%r13)
	movq %r10, 48(%r13)
	movq %r11, 56(%r13)

	# Advance to next group
	addq $64, %r13
	decq %r15
	jmp .Lgroup_loop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size sort8, .-sort8
