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
	subq $16, %rsp   # alignment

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

	# Bitonic sort network for 8 elements.
	# Stage 1: sort adjacent pairs
	# (0,1)
	cmpq %rcx, %rax
	jle 1f
	xchgq %rax, %rcx
1:
	# (2,3)
	cmpq %r8, %rdx
	jle 2f
	xchgq %rdx, %r8
2:
	# (4,5)
	cmpq %r9, %r10
	jle 3f
	xchgq %r10, %r9
3:
	# (6,7)
	cmpq %r12, %r11
	jle 4f
	xchgq %r11, %r12
4:

	# Stage 2: merge sorted pairs into sorted 4-groups
	# (0,2)
	cmpq %rdx, %rax
	jle 5f
	xchgq %rax, %rdx
5:
	# (1,3)
	cmpq %r8, %rcx
	jle 6f
	xchgq %rcx, %r8
6:
	# (4,6)
	cmpq %r11, %r10
	jle 7f
	xchgq %r10, %r11
7:
	# (5,7)
	cmpq %r12, %r9
	jle 8f
	xchgq %r9, %r12
8:

	# Stage 3: now we have two sorted 4-groups:
	#   Group A: positions 0-3 (rax, rcx, rdx, r8)
	#   Group B: positions 4-7 (r10, r11, r9, r12) -- wait, need to check ordering
	# Actually after stage 2:
	#   (0,1,2,3) is a sorted sequence? Let's re-verify.
	#
	# Let me use a well-known bitonic network for 8:
	# Comparators:
	# (0,1)(2,3)(4,5)(6,7)
	# (0,2)(1,3)(4,6)(5,7)
	# (0,4)(1,5)(2,6)(3,7)
	# (1,2)(5,6)
	# (3,4)
	# (2,3)(4,5)
	# (2,4)(3,5)
	# (3,4)

	# Stage 3: (0,4)(1,5)(2,6)(3,7)
	cmpq %r10, %rax
	jle 9f
	xchgq %rax, %r10
9:
	cmpq %r11, %rcx
	jle 10f
	xchgq %rcx, %r11
10:
	cmpq %r9, %rdx
	jle 11f
	xchgq %rdx, %r9
11:
	cmpq %r12, %r8
	jle 12f
	xchgq %r8, %r12
12:

	# Stage 4: (1,2)(5,6)
	cmpq %rdx, %rcx
	jle 13f
	xchgq %rcx, %rdx
13:
	cmpq %r9, %r11
	jle 14f
	xchgq %r11, %r9
14:

	# Stage 5: (3,4)
	cmpq %r10, %r8
	jle 15f
	xchgq %r8, %r10
15:

	# Stage 6: (2,3)(4,5)
	cmpq %r8, %rdx
	jle 16f
	xchgq %rdx, %r8
16:
	cmpq %r11, %r10
	jle 17f
	xchgq %r10, %r11
17:

	# Stage 7: (2,4)(3,5)
	cmpq %r10, %rdx
	jle 18f
	xchgq %rdx, %r10
18:
	cmpq %r11, %r8
	jle 19f
	xchgq %r8, %r11
19:

	# Stage 8: (3,4)
	cmpq %r10, %r8
	jle 20f
	xchgq %r8, %r10
20:

	# Store back
	movq %rax, (%r13)
	movq %rcx, 8(%r13)
	movq %rdx, 16(%r13)
	movq %r8, 24(%r13)
	movq %r10, 32(%r13)
	movq %r11, 40(%r13)
	movq %r9, 48(%r13)
	movq %r12, 56(%r13)

	# Advance
	addq $64, %r13
	decq %r14
	jne .Lloop

.Ldone:
	addq $16, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size sort8, .-sort8
	.section .note.GNU-stack,"",@progbits
