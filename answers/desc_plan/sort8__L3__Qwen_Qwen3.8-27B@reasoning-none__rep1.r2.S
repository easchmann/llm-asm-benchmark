	.text
	.globl sort8
	.type sort8, @function

sort8:
	# void sort8(long n, long *a)
	# %rdi = n, %rsi = a
	# n is a positive multiple of 8
	# Sort each group of 8 consecutive elements in place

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
	# Load 8 values
	movq 0(%rbx), %rax       # v0
	movq 8(%rbx), %rcx       # v1
	movq 16(%rbx), %r8       # v2
	movq 24(%rbx), %r9       # v3
	movq 32(%rbx), %r10      # v4
	movq 40(%rbx), %r11      # v5
	movq 48(%rbx), %r12      # v6
	movq 56(%rbx), %r13      # v7

	# Sorting network for 8 elements (19 compare-exchanges)
	# Round 1: (0,1), (2,3), (4,5), (6,7)
	cmpq %rcx, %rax
	jg 1f
	xchgq %rax, %rcx
1:
	cmpq %r9, %r8
	jg 2f
	xchgq %r8, %r9
2:
	cmpq %r11, %r10
	jg 3f
	xchgq %r10, %r11
3:
	cmpq %r13, %r12
	jg 4f
	xchgq %r12, %r13
4:

	# Round 2: (0,2), (1,3), (4,6), (5,7)
	cmpq %r8, %rax
	jg 5f
	xchgq %rax, %r8
5:
	cmpq %r9, %rcx
	jg 6f
	xchgq %rcx, %r9
6:
	cmpq %r12, %r10
	jg 7f
	xchgq %r10, %r12
7:
	cmpq %r13, %r11
	jg 8f
	xchgq %r11, %r13
8:

	# Round 3: (0,4), (1,5), (2,6), (3,7)
	cmpq %r10, %rax
	jg 9f
	xchgq %rax, %r10
9:
	cmpq %r11, %rcx
	jg 10f
	xchgq %rcx, %r11
10:
	cmpq %r12, %r8
	jg 11f
	xchgq %r8, %r12
11:
	cmpq %r13, %r9
	jg 12f
	xchgq %r9, %r13
12:

	# Round 4: (1,2), (5,6)
	cmpq %r8, %rcx
	jg 13f
	xchgq %rcx, %r8
13:
	cmpq %r12, %r11
	jg 14f
	xchgq %r11, %r12
14:

	# Round 5: (0,2), (1,3), (4,6), (5,7)
	cmpq %r8, %rax
	jg 15f
	xchgq %rax, %r8
15:
	cmpq %r9, %rcx
	jg 16f
	xchgq %rcx, %r9
16:
	cmpq %r12, %r10
	jg 17f
	xchgq %r10, %r12
17:
	cmpq %r13, %r11
	jg 18f
	xchgq %r11, %r13
18:

	# Round 6: (0,4), (1,5), (2,6), (3,7)
	cmpq %r10, %rax
	jg 19f
	xchgq %rax, %r10
19:
	cmpq %r11, %rcx
	jg 20f
	xchgq %rcx, %r11
20:
	cmpq %r12, %r8
	jg 21f
	xchgq %r8, %r12
21:
	cmpq %r13, %r9
	jg 22f
	xchgq %r9, %r13
22:

	# Round 7: (1,2), (5,6)
	cmpq %r8, %rcx
	jg 23f
	xchgq %rcx, %r8
23:
	cmpq %r12, %r11
	jg 24f
	xchgq %r11, %r12
24:

	# Round 8: (0,1), (2,3), (4,5), (6,7)
	cmpq %rcx, %rax
	jg 25f
	xchgq %rax, %rcx
25:
	cmpq %r9, %r8
	jg 26f
	xchgq %r8, %r9
26:
	cmpq %r11, %r10
	jg 27f
	xchgq %r10, %r11
27:
	cmpq %r13, %r12
	jg 28f
	xchgq %r12, %r13
28:

	# Store back
	movq %rax, 0(%rbx)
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
	ret

	.size sort8, .-sort8
