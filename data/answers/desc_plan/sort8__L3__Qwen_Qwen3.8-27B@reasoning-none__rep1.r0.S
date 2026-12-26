	.text
	.globl sort8
	.type sort8, @function

sort8:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx

	movq %rdi, %rax          # n
	shr $3, %rax             # n / 8 = number of groups
	movq %rax, %rcx          # loop counter (number of groups remaining)
	movq %rsi, %rdx          # pointer to current group base

.Lloop:
	# Load 8 longs from (%rdx) into ymm0 and ymm1
	# ymm0: lanes [0,1,2,3] hold a[0..3]
	# ymm1: lanes [0,1,2,3] hold a[4..7]
	vmovdqu (%rdx), %ymm0
	vmovdqu 32(%rdx), %ymm1

	# We need to sort 8 signed 64-bit integers.
	# We'll use a sorting network with compare-exchange operations.
	# For signed 64-bit, we use vpcmpgtd to get a mask, then vpblendvd to select min/max.
	#
	# Helper macro-like approach: to compare-exchange two lanes in the same ymm register,
	# we need to permute them to be in a known position, compare, blend, then permute back.
	# 
	# However, a simpler approach for 8 elements is to use a known sorting network.
	# Let's use the optimal 19-comparator network for 8 elements.
	#
	# Actually, let's use a different strategy: since we have only 8 elements,
	# we can unpack them into individual scalar registers, sort them with a simple 
	# algorithm, and repack. But that might be slower.
	#
	# Let's implement the sorting network using AVX instructions.
	# We'll work with ymm0 and ymm1, which hold 4 lanes each.
	#
	# The sorting network for 8 elements (indices 0-7):
	# Phase 1: (0,1), (2,3), (4,5), (6,7)
	# Phase 2: (0,2), (1,3), (4,6), (5,7)
	# Phase 3: (0,4), (1,5), (2,6), (3,7)
	# Phase 4: (1,2), (5,6)
	# Phase 5: (0,2), (1,3), (4,6), (5,7)
	# Phase 6: (0,4), (1,5), (2,6), (3,7)
	# Phase 7: (1,2), (5,6)
	# Phase 8: (0,1), (2,3), (4,5), (6,7)
	#
	# This is a standard 8-element sorting network.
	#
	# To implement compare-exchange between two lanes, we need to:
	# 1. Move the two values to the same position in a temporary register
	# 2. Compute min and max
	# 3. Move them back
	#
	# This is complex. Let's use a simpler approach: use scalar registers.
	# Load all 8 values into scalar registers, sort them, store back.

	# Load 8 values into scalar registers
	movq (%rdx), %rax
	movq 8(%rdx), %rcx
	movq 16(%rdx), %r8
	movq 24(%rdx), %r9
	movq 32(%rdx), %r10
	movq 40(%rdx), %r11
	movq 48(%rdx), %r12
	movq 56(%rdx), %r13

	# We need to save rbx which we already pushed, but we're using r8-r13 which are callee-saved?
	# No, r8-r11 are callee-saved in SysV, but r12-r15 are also callee-saved.
	# We already saved rbx. We need to save r8-r15 if we use them.
	# Let's use rbp, rbx, r12, r13, r14, r15 as scratch, plus r8, r9, r10, r11.
	# We need to save all callee-saved registers we use.
	# Let's save r8, r9, r10, r11, r12, r13, r14, r15.

	pushq %r8
	pushq %r9
	pushq %r10
	pushq %r11
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# We already have values in rax, rcx, r8, r9, r10, r11, r12, r13
	# Let's rename for clarity:
	# v0 = rax, v1 = rcx, v2 = r8, v3 = r9, v4 = r10, v5 = r11, v6 = r12, v7 = r13

	# Now sort these 8 values using a simple sorting algorithm.
	# Let's use insertion sort for simplicity, or a fixed sequence of compare-exchanges.

	# Compare-exchange helper: if a > b, swap them
	# We'll do a series of compare-exchanges.

	# Phase 1: (0,1), (2,3), (4,5), (6,7)
	cmpq %rcx, %rax
	jle 1f
	xchgq %rax, %rcx
1:
	cmpq %r9, %r8
	jle 2f
	xchgq %r8, %r9
2:
	cmpq %r11, %r10
	jle 3f
	xchgq %r10, %r11
3:
	cmpq %r13, %r12
	jle 4f
	xchgq %r12, %r13
4:

	# Phase 2: (0,2), (1,3), (4,6), (5,7)
	cmpq %r8, %rax
	jle 5f
	xchgq %rax, %r8
5:
	cmpq %r9, %rcx
	jle 6f
	xchgq %rcx, %r9
6:
	cmpq %r12, %r10
	jle 7f
	xchgq %r10, %r12
7:
	cmpq %r13, %r11
	jle 8f
	xchgq %r11, %r13
8:

	# Phase 3: (0,4), (1,5), (2,6), (3,7)
	cmpq %r10, %rax
	jle 9f
	xchgq %rax, %r10
9:
	cmpq %r11, %rcx
	jle 10f
	xchgq %rcx, %r11
10:
	cmpq %r12, %r8
	jle 11f
	xchgq %r8, %r12
11:
	cmpq %r13, %r9
	jle 12f
	xchgq %r9, %r13
12:

	# Phase 4: (1,2), (5,6)
	cmpq %r8, %rcx
	jle 13f
	xchgq %rcx, %r8
13:
	cmpq %r12, %r11
	jle 14f
	xchgq %r11, %r12
14:

	# Phase 5: (0,2), (1,3), (4,6), (5,7)
	cmpq %r8, %rax
	jle 15f
	xchgq %rax, %r8
15:
	cmpq %r9, %rcx
	jle 16f
	xchgq %rcx, %r9
16:
	cmpq %r12, %r10
	jle 17f
	xchgq %r10, %r12
17:
	cmpq %r13, %r11
	jle 18f
	xchgq %r11, %r13
18:

	# Phase 6: (0,4), (1,5), (2,6), (3,7)
	cmpq %r10, %rax
	jle 19f
	xchgq %rax, %r10
19:
	cmpq %r11, %rcx
	jle 20f
	xchgq %rcx, %r11
20:
	cmpq %r12, %r8
	jle 21f
	xchgq %r8, %r12
21:
	cmpq %r13, %r9
	jle 22f
	xchgq %r9, %r13
22:

	# Phase 7: (1,2), (5,6)
	cmpq %r8, %rcx
	jle 23f
	xchgq %rcx, %r8
23:
	cmpq %r12, %r11
	jle 24f
	xchgq %r11, %r12
24:

	# Phase 8: (0,1), (2,3), (4,5), (6,7)
	cmpq %rcx, %rax
	jle 25f
	xchgq %rax, %rcx
25:
	cmpq %r9, %r8
	jle 26f
	xchgq %r8, %r9
26:
	cmpq %r11, %r10
	jle 27f
	xchgq %r10, %r11
27:
	cmpq %r13, %r12
	jle 28f
	xchgq %r12, %r13
28:

	# Now store back
	movq %rax, (%rdx)
	movq %rcx, 8(%rdx)
	movq %r8, 16(%rdx)
	movq %r9, 24(%rdx)
	movq %r10, 32(%rdx)
	movq %r11, 40(%rdx)
	movq %r12, 48(%rdx)
	movq %r13, 56(%rdx)

	# Restore registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %r11
	popq %r10
	popq %r9
	popq %r8

	# Advance to next group
	addq $64, %rdx
	decq %rcx
	jnz .Lloop

	popq %rbx
	popq %rbp
	ret

	.size sort8, .-sort8
