	.text
	.globl sort8
	.type sort8, @function

sort8:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp   # alignment

	# %rdi = n, %rsi = a
	movq %rdi, %r14  # r14 = n
	movq %rsi, %r13  # r13 = a

	# groups = n / 8
	shr $3, %r14     # r14 = n/8

	testq %r14, %r14
	jz .Ldone

.Lloop:
	# Load 8 elements into registers
	movq (%r13), %rax       # a[0]
	movq 8(%r13), %rcx      # a[1]
	movq 16(%r13), %rdx     # a[2]
	movq 24(%r13), %r8      # a[3]
	movq 32(%r13), %r9      # a[4]
	movq 40(%r13), %r10     # a[5]
	movq 48(%r13), %r11     # a[6]
	movq 56(%r13), %r12     # a[7]

	# Bitonic sort network for 8 elements (ascending order).
	# Network:
	# (0,1) (2,3) (4,5) (6,7)
	# (0,2) (1,3) (4,6) (5,7)
	# (0,4) (1,5) (2,6) (3,7)
	# (1,2) (5,6)
	# (3,4)
	# (2,3) (4,5)
	# (2,4) (3,5)
	# (3,4)

	# Comparator helper: compare two registers and swap if needed (ascending)
	# We'll implement each compare-swap explicitly

	# (0,1): compare a[0] and a[1]
	cmpq %rcx, %rax
	jle 1f
	xchgq %rax, %rcx
1:
	# (2,3): compare a[2] and a[3]
	cmpq %r8, %rdx
	jle 2f
	xchgq %rdx, %r8
2:
	# (4,5): compare a[4] and a[5]
	cmpq %r10, %r9
	jle 3f
	xchgq %r9, %r10
3:
	# (6,7): compare a[6] and a[7]
	cmpq %r12, %r11
	jle 4f
	xchgq %r11, %r12
4:

	# (0,2): compare a[0] and a[2]
	cmpq %rdx, %rax
	jle 5f
	xchgq %rax, %rdx
5:
	# (1,3): compare a[1] and a[3]
	cmpq %r8, %rcx
	jle 6f
	xchgq %rcx, %r8
6:
	# (4,6): compare a[4] and a[6]
	cmpq %r11, %r9
	jle 7f
	xchgq %r9, %r11
7:
	# (5,7): compare a[5] and a[7]
	cmpq %r12, %r10
	jle 8f
	xchgq %r10, %r12
8:

	# (0,4): compare a[0] and a[4]
	cmpq %r9, %rax
	jle 9f
	xchgq %rax, %r9
9:
	# (1,5): compare a[1] and a[5]
	cmpq %r10, %rcx
	jle 10f
	xchgq %rcx, %r10
10:
	# (2,6): compare a[2] and a[6]
	cmpq %r11, %rdx
	jle 11f
	xchgq %rdx, %r11
11:
	# (3,7): compare a[3] and a[7]
	cmpq %r12, %r8
	jle 12f
	xchgq %r8, %r12
12:

	# (1,2): compare a[1] and a[2]
	cmpq %rdx, %rcx
	jle 13f
	xchgq %rcx, %rdx
13:
	# (5,6): compare a[5] and a[6]
	cmpq %r11, %r10
	jle 14f
	xchgq %r10, %r11
14:

	# (3,4): compare a[3] and a[4]
	cmpq %r9, %r8
	jle 15f
	xchgq %r8, %r9
15:

	# (2,3): compare a[2] and a[3]
	cmpq %r8, %rdx
	jle 16f
	xchgq %rdx, %r8
16:
	# (4,5): compare a[4] and a[5]
	cmpq %r10, %r9
	jle 17f
	xchgq %r9, %r10
17:

	# (2,4): compare a[2] and a[4]
	cmpq %r9, %rdx
	jle 18f
	xchgq %rdx, %r9
18:
	# (3,5): compare a[3] and a[5]
	cmpq %r10, %r8
	jle 19f
	xchgq %r8, %r10
19:

	# (3,4): compare a[3] and a[4]
	cmpq %r9, %r8
	jle 20f
	xchgq %r8, %r9
20:

	# Store back
	movq %rax, (%r13)
	movq %rcx, 8(%r13)
	movq %rdx, 16(%r13)
	movq %r8, 24(%r13)
	movq %r9, 32(%r13)
	movq %r10, 40(%r13)
	movq %r11, 48(%r13)
	movq %r12, 56(%r13)

	# Advance
	addq $64, %r13
	decq %r14
	jne .Lloop

.Ldone:
	addq $8, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size sort8, .-sort8
	.section .note.GNU-stack,"",@progbits
