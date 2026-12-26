	.text
	.globl sort8
	.type sort8, @function

sort8:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	movq	%rdi, %r12
	movq	%rsi, %r13
	shrq	$3, %r12
	jz	.Ldone

.Louter:
	movq	%r13, %rbx
	# Load 8 longs
	movq	(%rbx), %rax
	movq	8(%rbx), %rcx
	movq	16(%rbx), %rdx
	movq	24(%rbx), %r8
	movq	32(%rbx), %r9
	movq	40(%rbx), %r10
	movq	48(%rbx), %r11
	movq	56(%rbx), %r14

	# Compare-exchange (0,1): a0 vs a1
	cmpq	%rcx, %rax
	cmovgq	%rax, %rcx
	cmovgq	%rcx, %rax

	# (2,3): a2 vs a3
	cmpq	%r8, %rdx
	cmovgq	%rdx, %r8
	cmovgq	%r8, %rdx

	# (4,5): a4 vs a5
	cmpq	%r10, %r9
	cmovgq	%r9, %r10
	cmovgq	%r10, %r9

	# (6,7): a6 vs a7
	cmpq	%r14, %r11
	cmovgq	%r11, %r14
	cmovgq	%r14, %r11

	# (0,2): a0 vs a2
	cmpq	%rdx, %rax
	cmovgq	%rax, %rdx
	cmovgq	%rdx, %rax

	# (1,3): a1 vs a3
	cmpq	%r8, %rcx
	cmovgq	%rcx, %r8
	cmovgq	%r8, %rcx

	# (4,6): a4 vs a6
	cmpq	%r11, %r9
	cmovgq	%r9, %r11
	cmovgq	%r11, %r9

	# (5,7): a5 vs a7
	cmpq	%r14, %r10
	cmovgq	%r10, %r14
	cmovgq	%r14, %r10

	# (1,2): a1 vs a2
	cmpq	%rdx, %rcx
	cmovgq	%rcx, %rdx
	cmovgq	%rdx, %rcx

	# (5,6): a5 vs a6
	cmpq	%r11, %r10
	cmovgq	%r10, %r11
	cmovgq	%r11, %r10

	# (0,4): a0 vs a4
	cmpq	%r9, %rax
	cmovgq	%rax, %r9
	cmovgq	%r9, %rax

	# (3,7): a3 vs a7
	cmpq	%r14, %r8
	cmovgq	%r8, %r14
	cmovgq	%r14, %r8

	# (1,5): a1 vs a5
	cmpq	%r10, %rcx
	cmovgq	%rcx, %r10
	cmovgq	%r10, %rcx

	# (2,6): a2 vs a6
	cmpq	%r11, %rdx
	cmovgq	%rdx, %r11
	cmovgq	%r11, %rdx

	# (1,4): a1 vs a4
	cmpq	%r9, %rcx
	cmovgq	%rcx, %r9
	cmovgq	%r9, %rcx

	# (3,6): a3 vs a6
	cmpq	%r11, %r8
	cmovgq	%r8, %r11
	cmovgq	%r11, %r8

	# (2,4): a2 vs a4
	cmpq	%r9, %rdx
	cmovgq	%rdx, %r9
	cmovgq	%r9, %rdx

	# (3,5): a3 vs a5
	cmpq	%r10, %r8
	cmovgq	%r8, %r10
	cmovgq	%r10, %r8

	# (3,4): a3 vs a4
	cmpq	%r9, %r8
	cmovgq	%r8, %r9
	cmovgq	%r9, %r8

	# Store back 8 longs
	movq	%rax, (%rbx)
	movq	%rcx, 8(%rbx)
	movq	%rdx, 16(%rbx)
	movq	%r8, 24(%rbx)
	movq	%r9, 32(%rbx)
	movq	%r10, 40(%rbx)
	movq	%r11, 48(%rbx)
	movq	%r14, 56(%rbx)

	addq	$64, %r13
	decq	%r12
	jnz	.Louter

.Ldone:
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
