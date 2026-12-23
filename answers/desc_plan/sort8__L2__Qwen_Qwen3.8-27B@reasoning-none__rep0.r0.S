	.text
	.globl sort8
	.type sort8, @function
sort8:
	# RDI = n, RSI = a
	# We'll use RAX-R11 as temporaries for the 8 elements
	# Use R12 as loop counter (number of blocks = n/8)
	# Use R13 as current block pointer

	# Save callee-saved registers if we use them
	# Let's use R12 and R13 as callee-saved

	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rdi, %r12			# r12 = n
	# Number of blocks = n/8
	shrq	$3, %r12			# r12 = n/8
	movq	%rsi, %r13			# r13 = pointer to current block

.Lloop:
	cmpq	$0, %r12
	je	.Ldone

	# Load 8 elements into registers
	movq	(%r13), %rax			# a0
	movq	8(%r13), %rcx		# a1
	movq	16(%r13), %rdx		# a2
	movq	24(%r13), %r8		# a3
	movq	32(%r13), %r9		# a4
	movq	40(%r13), %r10		# a5
	movq	48(%r13), %r11		# a6
	movq	56(%r13), %rbx		# a7

	# Bitonic sort network for 8 elements
	# Stage 1: compare-swap (0,1), (2,3), (4,5), (6,7)
	cmpq	%rcx, %rax
	cmovgeq	%rax, %rcx
	cmovlq	%rcx, %rax
	cmpq	%r8, %rdx
	cmovgeq	%rdx, %r8
	cmovlq	%r8, %rdx
	cmpq	%r10, %r9
	cmovgeq	%r9, %r10
	cmovlq	%r10, %r9
	cmpq	%rbx, %r11
	cmovgeq	%r11, %rbx
	cmovlq	%rbx, %r11

	# Stage 2: compare-swap (0,2), (1,3), (4,6), (5,7)
	cmpq	%rdx, %rax
	cmovgeq	%rax, %rdx
	cmovlq	%rdx, %rax
	cmpq	%r8, %rcx
	cmovgeq	%rcx, %r8
	cmovlq	%r8, %rcx
	cmpq	%r11, %r9
	cmovgeq	%r9, %r11
	cmovlq	%r11, %r9
	cmpq	%rbx, %r10
	cmovgeq	%r10, %rbx
	cmovlq	%rbx, %r10

	# Stage 3: compare-swap (0,4), (1,5), (2,6), (3,7)
	cmpq	%r9, %rax
	cmovgeq	%rax, %r9
	cmovlq	%r9, %rax
	cmpq	%r10, %rcx
	cmovgeq	%rcx, %r10
	cmovlq	%r10, %rcx
	cmpq	%r11, %rdx
	cmovgeq	%rdx, %r11
	cmovlq	%r11, %rdx
	cmpq	%rbx, %r8
	cmovgeq	%r8, %rbx
	cmovlq	%rbx, %r8

	# Stage 4: compare-swap (0,1), (2,3), (4,5), (6,7)
	cmpq	%rcx, %rax
	cmovgeq	%rax, %rcx
	cmovlq	%rcx, %rax
	cmpq	%r8, %rdx
	cmovgeq	%rdx, %r8
	cmovlq	%r8, %rdx
	cmpq	%r10, %r9
	cmovgeq	%r9, %r10
	cmovlq	%r10, %r9
	cmpq	%rbx, %r11
	cmovgeq	%r11, %rbx
	cmovlq	%rbx, %r11

	# Stage 5: compare-swap (0,2), (1,3), (4,6), (5,7)
	cmpq	%rdx, %rax
	cmovgeq	%rax, %rdx
	cmovlq	%rdx, %rax
	cmpq	%r8, %rcx
	cmovgeq	%rcx, %r8
	cmovlq	%r8, %rcx
	cmpq	%r11, %r9
	cmovgeq	%r9, %r11
	cmovlq	%r11, %r9
	cmpq	%rbx, %r10
	cmovgeq	%r10, %rbx
	cmovlq	%rbx, %r10

	# Store back
	movq	%rax, (%r13)
	movq	%rcx, 8(%r13)
	movq	%rdx, 16(%r13)
	movq	%r8, 24(%r13)
	movq	%r9, 32(%r13)
	movq	%r10, 40(%r13)
	movq	%r11, 48(%r13)
	movq	%rbx, 56(%r13)

	addq	$64, %r13
	decq	%r12
	jmp	.Lloop

.Ldone:
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size sort8, .-sort8
