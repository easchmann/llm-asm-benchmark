	.text
	.globl sort8
	.type sort8, @function

sort8:
	# System V ABI:
	# %rdi = n (number of elements, multiple of 8)
	# %rsi = a (pointer to array)

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12   # r12 = n
	movq %rsi, %r13   # r13 = a pointer
	shr $3, %r12       # r12 = n/8 = number of groups

	# Check if we have any groups to process
	testq %r12, %r12
	je .Ldone

.Lgroup_loop:
	# r13 points to current group
	# Load 8 elements into registers
	# a0 = rax, a1 = rcx, a2 = r8, a3 = r9, a4 = r10, a5 = r11, a6 = r14, a7 = r15
	movq (%r13), %rax
	movq 8(%r13), %rcx
	movq 16(%r13), %r8
	movq 24(%r13), %r9
	movq 32(%r13), %r10
	movq 40(%r13), %r11
	movq 48(%r13), %r14
	movq 56(%r13), %r15

	# Selection sort: for position i, find min in [i..7] and put in a[i]
	# Position 0: ensure a[0] is min of all
	cmpq %rcx, %rax
	jle .L0_1
	xchgq %rax, %rcx
.L0_1:
	cmpq %r8, %rax
	jle .L0_2
	xchgq %rax, %r8
.L0_2:
	cmpq %r9, %rax
	jle .L0_3
	xchgq %rax, %r9
.L0_3:
	cmpq %r10, %rax
	jle .L0_4
	xchgq %rax, %r10
.L0_4:
	cmpq %r11, %rax
	jle .L0_5
	xchgq %rax, %r11
.L0_5:
	cmpq %r14, %rax
	jle .L0_6
	xchgq %rax, %r14
.L0_6:
	cmpq %r15, %rax
	jle .L0_7
	xchgq %rax, %r15
.L0_7:
	# Position 1: ensure a[1] is min of [1..7]
	cmpq %r8, %rcx
	jle .L1_1
	xchgq %rcx, %r8
.L1_1:
	cmpq %r9, %rcx
	jle .L1_2
	xchgq %rcx, %r9
.L1_2:
	cmpq %r10, %rcx
	jle .L1_3
	xchgq %rcx, %r10
.L1_3:
	cmpq %r11, %rcx
	jle .L1_4
	xchgq %rcx, %r11
.L1_4:
	cmpq %r14, %rcx
	jle .L1_5
	xchgq %rcx, %r14
.L1_5:
	cmpq %r15, %rcx
	jle .L1_6
	xchgq %rcx, %r15
.L1_6:
	# Position 2: ensure a[2] is min of [2..7]
	cmpq %r9, %r8
	jle .L2_1
	xchgq %r8, %r9
.L2_1:
	cmpq %r10, %r8
	jle .L2_2
	xchgq %r8, %r10
.L2_2:
	cmpq %r11, %r8
	jle .L2_3
	xchgq %r8, %r11
.L2_3:
	cmpq %r14, %r8
	jle .L2_4
	xchgq %r8, %r14
.L2_4:
	cmpq %r15, %r8
	jle .L2_5
	xchgq %r8, %r15
.L2_5:
	# Position 3: ensure a[3] is min of [3..7]
	cmpq %r10, %r9
	jle .L3_1
	xchgq %r9, %r10
.L3_1:
	cmpq %r11, %r9
	jle .L3_2
	xchgq %r9, %r11
.L3_2:
	cmpq %r14, %r9
	jle .L3_3
	xchgq %r9, %r14
.L3_3:
	cmpq %r15, %r9
	jle .L3_4
	xchgq %r9, %r15
.L3_4:
	# Position 4: ensure a[4] is min of [4..7]
	cmpq %r11, %r10
	jle .L4_1
	xchgq %r10, %r11
.L4_1:
	cmpq %r14, %r10
	jle .L4_2
	xchgq %r10, %r14
.L4_2:
	cmpq %r15, %r10
	jle .L4_3
	xchgq %r10, %r15
.L4_3:
	# Position 5: ensure a[5] is min of [5..7]
	cmpq %r14, %r11
	jle .L5_1
	xchgq %r11, %r14
.L5_1:
	cmpq %r15, %r11
	jle .L5_2
	xchgq %r11, %r15
.L5_2:
	# Position 6: ensure a[6] is min of [6..7]
	cmpq %r15, %r14
	jle .L6_1
	xchgq %r14, %r15
.L6_1:

	# Store sorted values back
	movq %rax, (%r13)
	movq %rcx, 8(%r13)
	movq %r8, 16(%r13)
	movq %r9, 24(%r13)
	movq %r10, 32(%r13)
	movq %r11, 40(%r13)
	movq %r14, 48(%r13)
	movq %r15, 56(%r13)

	addq $64, %r13   # advance to next group (8 * 8 bytes = 64 bytes)
	decq %r12
	jne .Lgroup_loop

.Ldone:
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	popq %rbp
	ret

	.size sort8, .-sort8
