	.code64
	.globl sort8
	.text
	.type sort8, @function

sort8:
	pushq %rbx
	pushq %r8
	pushq %r9
	pushq %r10
	pushq %r11
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %rcx
	shrq $3, %rcx
	movq %rsi, %rbx

.loop:
	# Load 8 elements
	movq (%rbx), %r8
	movq 8(%rbx), %r9
	movq 16(%rbx), %r10
	movq 24(%rbx), %r11
	movq 32(%rbx), %r12
	movq 40(%rbx), %r13
	movq 48(%rbx), %r14
	movq 56(%rbx), %r15

	# Phase 1a: Sort r8,r9,r10,r11 ascending
	# 4-sorter network: (0,1), (2,3), (0,2), (1,3), (1,2)
	cmpq %r9, %r8
	jle 1f
	xchgq %r8, %r9
1:
	cmpq %r11, %r10
	jle 1f
	xchgq %r10, %r11
1:
	cmpq %r10, %r8
	jle 1f
	xchgq %r8, %r10
1:
	cmpq %r11, %r9
	jle 1f
	xchgq %r9, %r11
1:
	cmpq %r10, %r9
	jle 1f
	xchgq %r9, %r10
1:

	# Phase 1b: Sort r12,r13,r14,r15 descending
	# 4-sorter network: (0,1), (2,3), (0,2), (1,3), (1,2) with max-to-first
	cmpq %r13, %r12
	jge 1f
	xchgq %r12, %r13
1:
	cmpq %r15, %r14
	jge 1f
	xchgq %r14, %r15
1:
	cmpq %r14, %r12
	jge 1f
	xchgq %r12, %r14
1:
	cmpq %r15, %r13
	jge 1f
	xchgq %r13, %r15
1:
	cmpq %r14, %r13
	jge 1f
	xchgq %r13, %r14
1:

	# Phase 2: Bitonic merge, compare distance 4, min to first half
	cmpq %r12, %r8
	jle 1f
	xchgq %r8, %r12
1:
	cmpq %r13, %r9
	jle 1f
	xchgq %r9, %r13
1:
	cmpq %r14, %r10
	jle 1f
	xchgq %r10, %r14
1:
	cmpq %r15, %r11
	jle 1f
	xchgq %r11, %r15
1:

	# Phase 3: Compare distance 2, min to first in each pair
	cmpq %r10, %r8
	jle 1f
	xchgq %r8, %r10
1:
	cmpq %r11, %r9
	jle 1f
	xchgq %r9, %r11
1:
	cmpq %r14, %r12
	jle 1f
	xchgq %r12, %r14
1:
	cmpq %r15, %r13
	jle 1f
	xchgq %r13, %r15
1:

	# Phase 4: Compare distance 1, min to first in each pair
	cmpq %r9, %r8
	jle 1f
	xchgq %r8, %r9
1:
	cmpq %r11, %r10
	jle 1f
	xchgq %r10, %r11
1:
	cmpq %r13, %r12
	jle 1f
	xchgq %r12, %r13
1:
	cmpq %r15, %r14
	jle 1f
	xchgq %r14, %r15
1:

	# Store 8 sorted elements
	movq %r8, (%rbx)
	movq %r9, 8(%rbx)
	movq %r10, 16(%rbx)
	movq %r11, 24(%rbx)
	movq %r12, 32(%rbx)
	movq %r13, 40(%rbx)
	movq %r14, 48(%rbx)
	movq %r15, 56(%rbx)

	addq $64, %rbx
	decq %rcx
	jnz .loop

	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %r11
	popq %r10
	popq %r9
	popq %r8
	popq %rbx
	ret

	.size sort8, .-sort8
