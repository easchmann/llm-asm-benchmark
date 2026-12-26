	.text
	.globl sort8
	.type sort8, @function

sort8:
	# void sort8(long n, long *a)
	# %rdi = n, %rsi = a
	# n is a positive multiple of 8
	# Sort each group of 8 consecutive elements in place

	# Save callee-saved registers we'll use
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r14          # r14 = n
	movq %rsi, %rbx          # rbx = pointer a

	shrq $3, %r14            # r14 = n/8 = number of groups

	cmpq $0, %r14
	jle .Ldone

.Lloop:
	# Load 8 values into general-purpose registers
	movq (%rbx), %rax         # v0
	movq 8(%rbx), %rcx        # v1
	movq 16(%rbx), %r8        # v2
	movq 24(%rbx), %r9        # v3
	movq 32(%rbx), %r10       # v4
	movq 40(%rbx), %r11       # v5
	movq 48(%rbx), %r12       # v6
	movq 56(%rbx), %r13       # v7

	# Sorting network for 8 elements (19 compare-exchanges)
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

	# Store back
	movq %rax, (%rbx)
	movq %rcx, 8(%rbx)
	movq %r8, 16(%rbx)
	movq %r9, 24(%rbx)
	movq %r10, 32(%rbx)
	movq %r11, 40(%rbx)
	movq %r12, 48(%rbx)
	movq %r13, 56(%rbx)

	# Advance to next group
	addq $64, %rbx
	decq %r14
	jnz .Lloop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	leave
	ret

	.size sort8, .-sort8
