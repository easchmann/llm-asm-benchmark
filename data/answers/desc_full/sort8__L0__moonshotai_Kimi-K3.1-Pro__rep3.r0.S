	.text
	.globl	sort8
	.type	sort8, @function

	# Compare-exchange two registers containing signed 64-bit values.
	# %rax holds the original value of the first register.
	.macro	COMPARE_EXCHANGE lo, hi
	movq	\lo, %rax
	cmpq	\hi, \lo
	cmovg	\hi, \lo
	cmovg	%rax, \hi
	.endm

	.p2align	4
sort8:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13

	# %rsi = current group, %rdi = one past the final element.
	leaq	(%rsi,%rdi,8), %rdi

	.p2align	4
.Lsort8_loop:
	movq	 0(%rsi), %r8		# v[0]
	movq	 8(%rsi), %r9		# v[1]
	movq	16(%rsi), %r10		# v[2]
	movq	24(%rsi), %r11		# v[3]
	movq	32(%rsi), %rbx		# v[4]
	movq	40(%rsi), %rbp		# v[5]
	movq	48(%rsi), %r12		# v[6]
	movq	56(%rsi), %r13		# v[7]

	COMPARE_EXCHANGE %r8,  %r9	# 0, 1
	COMPARE_EXCHANGE %r10, %r11	# 2, 3
	COMPARE_EXCHANGE %rbx, %rbp	# 4, 5
	COMPARE_EXCHANGE %r12, %r13	# 6, 7
	COMPARE_EXCHANGE %r8,  %r10	# 0, 2
	COMPARE_EXCHANGE %r9,  %r11	# 1, 3
	COMPARE_EXCHANGE %rbx, %r12	# 4, 6
	COMPARE_EXCHANGE %rbp, %r13	# 5, 7
	COMPARE_EXCHANGE %r9,  %r10	# 1, 2
	COMPARE_EXCHANGE %rbp, %r12	# 5, 6
	COMPARE_EXCHANGE %r8,  %rbx	# 0, 4
	COMPARE_EXCHANGE %r11, %r13	# 3, 7
	COMPARE_EXCHANGE %r9,  %rbp	# 1, 5
	COMPARE_EXCHANGE %r10, %r12	# 2, 6
	COMPARE_EXCHANGE %r9,  %rbx	# 1, 4
	COMPARE_EXCHANGE %r11, %r12	# 3, 6
	COMPARE_EXCHANGE %r10, %rbx	# 2, 4
	COMPARE_EXCHANGE %r11, %rbp	# 3, 5
	COMPARE_EXCHANGE %r11, %rbx	# 3, 4

	movq	%r8,   0(%rsi)
	movq	%r9,   8(%rsi)
	movq	%r10, 16(%rsi)
	movq	%r11, 24(%rsi)
	movq	%rbx, 32(%rsi)
	movq	%rbp, 40(%rsi)
	movq	%r12, 48(%rsi)
	movq	%r13, 56(%rsi)

	addq	$64, %rsi
	cmpq	%rsi, %rdi
	jne	.Lsort8_loop

	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
