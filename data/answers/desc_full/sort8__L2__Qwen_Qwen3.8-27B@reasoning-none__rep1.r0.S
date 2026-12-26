	.text
	.globl sort8
	.type sort8, @function

# void sort8(long n, long *a)
# System V AMD64: rdi = n, rsi = a
# n is a positive multiple of 8, so number of groups = n/8 is positive.
# For each group of 8 consecutive long values, sort them in place.

sort8:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# rdi = n, rsi = a
	# Compute number of groups = n / 8
	movq %rdi, %r12
	shr $3, %r12          # r12 = n / 8

	jmp .sort_loop_check

.sort_loop:
	# r13 = index of current group (0-based), initially 0, incremented at end
	# base pointer for this group: a + 8*r13
	# We load 8 longs from a + 8*r13.

	movq %r13, %r14
	shlq $3, %r14
	leaq 0(,%r14,8), %r14   # r14 = 8 * r13
	addq %rsi, %r14          # r14 = a + 8*r13

	# Load 8 values into registers
	movq 0(%r14), %r15        # v0
	movq 8(%r14), %rbx        # v1
	movq 16(%r14), %r12       # v2 -- wait, r12 is used for count. Let me use different registers.

	# Let me redo with proper register allocation.
	# We have: rdi(n), rsi(a), r12(count/groups), r13(group index)
	# Need 8 data registers + base pointer.
	# Use: rax, rcx, rdx, r8, r9, r10, r11, r14 for the 8 values
	# r15 for base pointer, rbx for temp

	jmp .sort_loop_body

.sort_loop_body:
	# r13 = group index
	# Compute base
	movq %r13, %rax
	shlq $3, %rax
	leaq 0(,%rax,8), %rax
	addq %rsi, %rax          # rax = base address of this group

	# Load 8 values
	movq 0(%rax),  %rcx     # v0
	movq 8(%rax),  %rdx     # v1
	movq 16(%rax), %r8      # v2
	movq 24(%rax), %r9      # v3
	movq 32(%rax), %r10     # v4
	movq 40(%rax), %r11     # v5
	movq 48(%rax), %r14     # v6
	movq 56(%rax), %r15     # v7

	# Sort 8 values using sorting network for 8 elements.
	# The optimal sorting network for 8 elements has 19 comparators.
	# A known 8-sorter network:
	# Phase 1 (4 comparators):
	#   (0,4), (1,5), (2,6), (3,7)
	# Phase 2 (4 comparators):
	#   (0,2), (1,3), (4,6), (5,7)
	# Phase 3 (6 comparators):
	#   (0,1), (2,3), (4,5), (6,7), (2,6), (3,7)
	# Phase 4 (4 comparators):
	#   (1,2), (3,4), (5,6), (1,6)
	# Phase 5 (1 comparator):
	#   (3,5)
	# Total: 4+4+6+4+1 = 19

	# Helper macro for min/max:
	# We'll do inline cmp + cmov.

	# Comparator (i,j): ensure v_i <= v_j
	# cmp v_i, v_j; cmovg to swap if v_i > v_j

	# Phase 1: (0,4), (1,5), (2,6), (3,7)
	# (0,4): rcx vs r10
	cmpq %r10, %rcx
	cmovg %rcx, %r10
	cmovl %r10, %rcx
	# (1,5): rdx vs r11
	cmpq %r11, %rdx
	cmovg %rdx, %r11
	cmovl %r11, %rdx
	# (2,6): r8 vs r14
	cmpq %r14, %r8
	cmovg %r8, %r14
	cmovl %r14, %r8
	# (3,7): r9 vs r15
	cmpq %r15, %r9
	cmovg %r9, %r15
	cmovl %r15, %r9

	# Phase 2: (0,2), (1,3), (4,6), (5,7)
	# (0,2): rcx vs r8
	cmpq %r8, %rcx
	cmovg %rcx, %r8
	cmovl %r8, %rcx
	# (1,3): rdx vs r9
	cmpq %r9, %rdx
	cmovg %rdx, %r9
	cmovl %r9, %rdx
	# (4,6): r10 vs r14
	cmpq %r14, %r10
	cmovg %r10, %r14
	cmovl %r14, %r10
	# (5,7): r11 vs r15
	cmpq %r15, %r11
	cmovg %r11, %r15
	cmovl %r15, %r11

	# Phase 3: (0,1), (2,3), (4,5), (6,7), (2,6), (3,7)
	# (0,1): rcx vs rdx
	cmpq %rdx, %rcx
	cmovg %rcx, %rdx
	cmovl %rdx, %rcx
	# (2,3): r8 vs r9
	cmpq %r9, %r8
	cmovg %r8, %r9
	cmovl %r9, %r8
	# (4,5): r10 vs r11
	cmpq %r11, %r10
	cmovg %r10, %r11
	cmovl %r11, %r10
	# (6,7): r14 vs r15
	cmpq %r15, %r14
	cmovg %r14, %r15
	cmovl %r15, %r14
	# (2,6): r8 vs r14
	cmpq %r14, %r8
	cmovg %r8, %r14
	cmovl %r14, %r8
	# (3,7): r9 vs r15
	cmpq %r15, %r9
	cmovg %r9, %r15
	cmovl %r15, %r9

	# Phase 4: (1,2), (3,4), (5,6), (1,6)
	# (1,2): rdx vs r8
	cmpq %r8, %rdx
	cmovg %rdx, %r8
	cmovl %r8, %rdx
	# (3,4): r9 vs r10
	cmpq %r10, %r9
	cmovg %r9, %r10
	cmovl %r10, %r9
	# (5,6): r11 vs r14
	cmpq %r14, %r11
	cmovg %r11, %r14
	cmovl %r14, %r11
	# (1,6): rdx vs r14
	cmpq %r14, %rdx
	cmovg %rdx, %r14
	cmovl %r14, %rdx

	# Phase 5: (3,5)
	# (3,5): r9 vs r11
	cmpq %r11, %r9
	cmovg %r9, %r11
	cmovl %r11, %r9

	# Store back the sorted values
	movq %rcx,  0(%rax)
	movq %rdx,  8(%rax)
	movq %r8,  16(%rax)
	movq %r9,  24(%rax)
	movq %r10, 32(%rax)
	movq %r11, 40(%rax)
	movq %r14, 48(%rax)
	movq %r15, 56(%rax)

	# Next group
	addq $1, %r13

.sort_loop_check:
	cmpq %r12, %r13
	jl .sort_loop

	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size sort8, .-sort8
