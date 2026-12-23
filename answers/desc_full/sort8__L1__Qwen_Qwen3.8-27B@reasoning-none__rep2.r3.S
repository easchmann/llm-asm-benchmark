	.text
	.globl sort8
	.type sort8, @function

	# sort8(long n, long *a)
	# Sort each group of 8 consecutive 64-bit signed integers in ascending order.
	# n is a positive multiple of 8.

	# We use a sorting network for 8 elements.
	# The standard optimal sorting network for 8 keys has 19 comparators.
	# We'll use the "odd-even mergesort" or a known optimal network.
	#
	# One optimal network (from Knuth, or various references):
	# (0,1) (2,3) (4,5) (6,7)
	# (0,2) (1,3) (4,6) (5,7)
	# (0,4) (1,5) (2,6) (3,7)
	# (1,2) (5,6)
	# (2,4) (3,5)
	# (2,3) (4,5)
	# (3,4)
	# That's 4+4+4+2+2+2+1 = 19 comparators.

	# System V calling convention:
	# %rdi = n
	# %rsi = a

sort8:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# %rdi = n, %rsi = a
	movq %rdi, %r14      # r14 = n
	movq %rsi, %r12      # r12 = a
	movq %r12, %r13      # r13 = current pointer

	# number of groups = n / 8
	movq %r14, %r15
	shrq $3, %r15        # r15 = n/8

.Lgroup_loop:
	cmpq $0, %r15
	je .Ldone

	# Load 8 longs
	movq 0(%r13), %rax       # e0
	movq 8(%r13), %rcx       # e1
	movq 16(%r13), %rdx      # e2
	movq 24(%r13), %r8       # e3
	movq 32(%r13), %rbx      # e4
	movq 40(%r13), %r9       # e5
	movq 48(%r13), %r10      # e6
	movq 56(%r13), %r11      # e7

	# We need a temp register for swaps. Use %r15 (we already have the loop count,
	# but we can use it as temp since we'll restore the loop count... actually we
	# need to decrement %r15 at the end. Let's use %r14 as temp? No, %r14 holds n.
	# Let's just save %r15 and use it, or better: we can use the stack.
	# Actually, let's just use %r15 as temp. We'll decrement it after the sort.
	# But we need %r15 for the loop count. Let's save it.
	# Alternatively, we can do the compare-swap without a temp using 3 cmovs,
	# but that's 3 instructions per swap vs 4 with temp. Let's use %r15 as temp
	# and save/restore it, or just be careful.

	# Actually, the cleanest approach: use a local temp on the stack.
	# But that's slower. Let's use %r15 and just make sure we handle the loop count.
	# We'll save %r15, use it as temp, then restore and decrement.

	pushq %r15            # save loop count

	# Define a macro-like sequence for compare-swap:
	# If reg_a > reg_b, swap them.
	# cmpq reg_a, reg_b
	# cmovg reg_a, %r15
	# cmovg reg_b, reg_a
	# cmovg %r15, reg_b

	# (0,1): e0, e1 -> %rax, %rcx
	cmpq %rax, %rcx
	cmovg %rax, %r15
	cmovg %rcx, %rax
	cmovg %r15, %rcx

	# (2,3): e2, e3 -> %rdx, %r8
	cmpq %rdx, %r8
	cmovg %rdx, %r15
	cmovg %r8, %rdx
	cmovg %r15, %r8

	# (4,5): e4, e5 -> %rbx, %r9
	cmpq %rbx, %r9
	cmovg %rbx, %r15
	cmovg %r9, %rbx
	cmovg %r15, %r9

	# (6,7): e6, e7 -> %r10, %r11
	cmpq %r10, %r11
	cmovg %r10, %r15
	cmovg %r11, %r10
	cmovg %r15, %r11

	# (0,2): e0, e2 -> %rax, %rdx
	cmpq %rax, %rdx
	cmovg %rax, %r15
	cmovg %rdx, %rax
	cmovg %r15, %rdx

	# (1,3): e1, e3 -> %rcx, %r8
	cmpq %rcx, %r8
	cmovg %rcx, %r15
	cmovg %r8, %rcx
	cmovg %r15, %r8

	# (4,6): e4, e6 -> %rbx, %r10
	cmpq %rbx, %r10
	cmovg %rbx, %r15
	cmovg %r10, %rbx
	cmovg %r15, %r10

	# (5,7): e5, e7 -> %r9, %r11
	cmpq %r9, %r11
	cmovg %r9, %r15
	cmovg %r11, %r9
	cmovg %r15, %r11

	# (0,4): e0, e4 -> %rax, %rbx
	cmpq %rax, %rbx
	cmovg %rax, %r15
	cmovg %rbx, %rax
	cmovg %r15, %rbx

	# (1,5): e1, e5 -> %rcx, %r9
	cmpq %rcx, %r9
	cmovg %rcx, %r15
	cmovg %r9, %rcx
	cmovg %r15, %r9

	# (2,6): e2, e6 -> %rdx, %r10
	cmpq %rdx, %r10
	cmovg %rdx, %r15
	cmovg %r10, %rdx
	cmovg %r15, %r10

	# (3,7): e3, e7 -> %r8, %r11
	cmpq %r8, %r11
	cmovg %r8, %r15
	cmovg %r11, %r8
	cmovg %r15, %r11

	# (1,2): e1, e2 -> %rcx, %rdx
	cmpq %rcx, %rdx
	cmovg %rcx, %r15
	cmovg %rdx, %rcx
	cmovg %r15, %rdx

	# (5,6): e5, e6 -> %r9, %r10
	cmpq %r9, %r10
	cmovg %r9, %r15
	cmovg %r10, %r9
	cmovg %r15, %r10

	# (2,4): e2, e4 -> %rdx, %rbx
	cmpq %rdx, %rbx
	cmovg %rdx, %r15
	cmovg %rbx, %rdx
	cmovg %r15, %rbx

	# (3,5): e3, e5 -> %r8, %r9
	cmpq %r8, %r9
	cmovg %r8, %r15
	cmovg %r9, %r8
	cmovg %r15, %r9

	# (2,3): e2, e3 -> %rdx, %r8
	cmpq %rdx, %r8
	cmovg %rdx, %r15
	cmovg %r8, %rdx
	cmovg %r15, %r8

	# (4,5): e4, e5 -> %rbx, %r9
	cmpq %rbx, %r9
	cmovg %rbx, %r15
	cmovg %r9, %rbx
	cmovg %r15, %r9

	# (3,4): e3, e4 -> %r8, %rbx
	cmpq %r8, %rbx
	cmovg %r8, %r15
	cmovg %rbx, %r8
	cmovg %r15, %rbx

	popq %r15            # restore loop count

	# Store back
	movq %rax, 0(%r13)
	movq %rcx, 8(%r13)
	movq %rdx, 16(%r13)
	movq %r8, 24(%r13)
	movq %rbx, 32(%r13)
	movq %r9, 40(%r13)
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
	leave
	ret

	.size sort8, .-sort8
