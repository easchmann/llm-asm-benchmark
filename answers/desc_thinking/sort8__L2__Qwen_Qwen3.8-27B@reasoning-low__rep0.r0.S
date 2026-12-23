	.globl sort8
	.type sort8, @function

sort8:
	pushq %r12
	pushq %r13
	pushq %r14
	leaq (%rsi, %rdi), %r14

.loop:
	movq (%rsi), %rax
	movq 8(%rsi), %rcx
	movq 16(%rsi), %rdx
	movq 24(%rsi), %r8
	movq 32(%rsi), %r9
	movq 40(%rsi), %r10
	movq 48(%rsi), %r11
	movq 56(%rsi), %r12

	/* Step 1: (0,1) asc, (2,3) desc, (4,5) asc, (6,7) desc */
	movq %rax, %r13
	cmpq %rcx, %rax
	cmovgq %rcx, %rax
	cmovgq %r13, %rcx
	movq %rdx, %r13
	cmpq %rdx, %r8
	cmovgq %r8, %rdx
	cmovgq %r13, %r8
	movq %r9, %r13
	cmpq %r10, %r9
	cmovgq %r10, %r9
	cmovgq %r13, %r10
	movq %r11, %r13
	cmpq %r11, %r12
	cmovgq %r12, %r11
	cmovgq %r13, %r12

	/* Step 2: (0,2) asc, (1,3) asc, (0,1) asc, (2,3) asc */
	movq %rax, %r13
	cmpq %rdx, %rax
	cmovgq %rdx, %rax
	cmovgq %r13, %rdx
	movq %rcx, %r13
	cmpq %r8, %rcx
	cmovgq %r8, %rcx
	cmovgq %r13, %r8
	movq %rax, %r13
	cmpq %rcx, %rax
	cmovgq %rcx, %rax
	cmovgq %r13, %rcx
	movq %rdx, %r13
	cmpq %r8, %rdx
	cmovgq %r8, %rdx
	cmovgq %r13, %r8

	/* Step 3: (4,6) desc, (5,7) desc, (4,5) desc, (6,7) desc */
	movq %r9, %r13
	cmpq %r9, %r11
	cmovgq %r11, %r9
	cmovgq %r13, %r11
	movq %r10, %r13
	cmpq %r10, %r12
	cmovgq %r12, %r10
	cmovgq %r13, %r12
	movq %r9, %r13
	cmpq %r9, %r10
	cmovgq %r10, %r9
	cmovgq %r13, %r10
	movq %r11, %r13
	cmpq %r11, %r12
	cmovgq %r12, %r11
	cmovgq %r13, %r12

	/* Step 4: (0,4) asc, (1,5) asc, (2,6) asc, (3,7) asc */
	movq %rax, %r13
	cmpq %r9, %rax
	cmovgq %r9, %rax
	cmovgq %r13, %r9
	movq %rcx, %r13
	cmpq %r10, %rcx
	cmovgq %r10, %rcx
	cmovgq %r13, %r10
	movq %rdx, %r13
	cmpq %r11, %rdx
	cmovgq %r11, %rdx
	cmovgq %r13, %r11
	movq %r8, %r13
	cmpq %r12, %r8
	cmovgq %r12, %r8
	cmovgq %r13, %r12

	/* Step 5: (0,2) asc, (1,3) asc, (0,1) asc, (2,3) asc */
	movq %rax, %r13
	cmpq %rdx, %rax
	cmovgq %rdx, %rax
	cmovgq %r13, %rdx
	movq %rcx, %r13
	cmpq %r8, %rcx
	cmovgq %r8, %rcx
	cmovgq %r13, %r8
	movq %rax, %r13
	cmpq %rcx, %rax
	cmovgq %rcx, %rax
	cmovgq %r13, %rcx
	movq %rdx, %r13
	cmpq %r8, %rdx
	cmovgq %r8, %rdx
	cmovgq %r13, %r8

	/* Step 6: (4,6) asc, (5,7) asc, (4,5) asc, (6,7) asc */
	movq %r9, %r13
	cmpq %r11, %r9
	cmovgq %r11, %r9
	cmovgq %r13, %r11
	movq %r10, %r13
	cmpq %r12, %r10
	cmovgq %r12, %r10
	cmovgq %r13, %r12
	movq %r9, %r13
	cmpq %r10, %r9
	cmovgq %r10, %r9
	cmovgq %r13, %r10
	movq %r11, %r13
	cmpq %r12, %r11
	cmovgq %r12, %r11
	cmovgq %r13, %r12

	/* Store back */
	movq %rax, (%rsi)
	movq %rcx, 8(%rsi)
	movq %rdx, 16(%rsi)
	movq %r8, 24(%rsi)
	movq %r9, 32(%rsi)
	movq %r10, 40(%rsi)
	movq %r11, 48(%rsi)
	movq %r12, 56(%rsi)

	addq $64, %rsi
	cmpq %r14, %rsi
	jb .loop

	popq %r14
	popq %r13
	popq %r12
	ret
	.size sort8, .-sort8
