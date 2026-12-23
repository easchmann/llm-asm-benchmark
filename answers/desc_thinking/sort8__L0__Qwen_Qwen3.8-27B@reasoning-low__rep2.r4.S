	.code64
	.text
	.globl sort8
	.type sort8, @function

sort8:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14

	movq %rsi, %r12
	movq %rdi, %r13
	shr $3, %r13

.Loop:
	movq (%r12), %rax
	movq 8(%r12), %rbx
	movq 16(%r12), %rcx
	movq 24(%r12), %rdx
	movq 32(%r12), %r8
	movq 40(%r12), %r9
	movq 48(%r12), %r10
	movq 56(%r12), %r11

	# CE(0,1)
	cmpq %rax, %rbx
	movq %rax, %r14
	cmovlq %rbx, %rax
	cmovlq %r14, %rbx

	# CE(2,3)
	cmpq %rcx, %rdx
	movq %rcx, %r14
	cmovlq %rdx, %rcx
	cmovlq %r14, %rdx

	# CE(4,5)
	cmpq %r8, %r9
	movq %r8, %r14
	cmovlq %r9, %r8
	cmovlq %r14, %r9

	# CE(6,7)
	cmpq %r10, %r11
	movq %r10, %r14
	cmovlq %r11, %r10
	cmovlq %r14, %r11

	# CE(0,2)
	cmpq %rax, %rcx
	movq %rax, %r14
	cmovlq %rcx, %rax
	cmovlq %r14, %rcx

	# CE(1,3)
	cmpq %rbx, %rdx
	movq %rbx, %r14
	cmovlq %rdx, %rbx
	cmovlq %r14, %rdx

	# CE(4,6)
	cmpq %r8, %r10
	movq %r8, %r14
	cmovlq %r10, %r8
	cmovlq %r14, %r10

	# CE(5,7)
	cmpq %r9, %r11
	movq %r9, %r14
	cmovlq %r11, %r9
	cmovlq %r14, %r11

	# CE(1,2)
	cmpq %rbx, %rcx
	movq %rbx, %r14
	cmovlq %rcx, %rbx
	cmovlq %r14, %rcx

	# CE(5,6)
	cmpq %r9, %r10
	movq %r9, %r14
	cmovlq %r10, %r9
	cmovlq %r14, %r10

	# CE(0,4)
	cmpq %rax, %r8
	movq %rax, %r14
	cmovlq %r8, %rax
	cmovlq %r14, %r8

	# CE(3,7)
	cmpq %rdx, %r11
	movq %rdx, %r14
	cmovlq %r11, %rdx
	cmovlq %r14, %r11

	# CE(1,5)
	cmpq %rbx, %r9
	movq %rbx, %r14
	cmovlq %r9, %rbx
	cmovlq %r14, %r9

	# CE(2,6)
	cmpq %rcx, %r10
	movq %rcx, %r14
	cmovlq %r10, %rcx
	cmovlq %r14, %r10

	# CE(1,4)
	cmpq %rbx, %r8
	movq %rbx, %r14
	cmovlq %r8, %rbx
	cmovlq %r14, %r8

	# CE(3,6)
	cmpq %rdx, %r10
	movq %rdx, %r14
	cmovlq %r10, %rdx
	cmovlq %r14, %r10

	# CE(2,4)
	cmpq %rcx, %r8
	movq %rcx, %r14
	cmovlq %r8, %rcx
	cmovlq %r14, %r8

	# CE(3,5)
	cmpq %rdx, %r9
	movq %rdx, %r14
	cmovlq %r9, %rdx
	cmovlq %r14, %r9

	# CE(3,4)
	cmpq %rdx, %r8
	movq %rdx, %r14
	cmovlq %r8, %rdx
	cmovlq %r14, %r8

	movq %rax, (%r12)
	movq %rbx, 8(%r12)
	movq %rcx, 16(%r12)
	movq %rdx, 24(%r12)
	movq %r8, 32(%r12)
	movq %r9, 40(%r12)
	movq %r10, 48(%r12)
	movq %r11, 56(%r12)

	addq $64, %r12
	decq %r13
	jnz .Loop

	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size sort8, .-sort8
