	.text
	.globl	sort8
	.type	sort8, @function

	/* Compare-exchange two registers, using %rbp as temporary storage.
	   Signed 64-bit comparison: first register receives the minimum. */
	.macro	CS a, b
	movq	\a, %rbp
	cmpq	\b, \a
	cmovg	\b, \a
	cmovg	%rbp, \b
	.endm

	.p2align	4
sort8:
	pushq	%rbp
	pushq	%rbx

	/* %rdi = one-past-the-end pointer, %rsi = current group pointer. */
	leaq	(%rsi,%rdi,8), %rdi

.Lsort8_group:
	movq	 0(%rsi), %rax
	movq	 8(%rsi), %rbx
	movq	16(%rsi), %rcx
	movq	24(%rsi), %rdx
	movq	32(%rsi), %r8
	movq	40(%rsi), %r9
	movq	48(%rsi), %r10
	movq	56(%rsi), %r11

	/* Batcher odd-even mergesort network: 19 compare-exchanges. */
	CS	%rax, %rbx
	CS	%rcx, %rdx
	CS	%r8,  %r9
	CS	%r10, %r11

	CS	%rax, %rcx
	CS	%rbx, %rdx
	CS	%r8,  %r10
	CS	%r9,  %r11

	CS	%rbx, %rcx
	CS	%r9,  %r10

	CS	%rax, %r8
	CS	%rbx, %r9
	CS	%rcx, %r10
	CS	%rdx, %r11

	CS	%rcx, %r8
	CS	%rdx, %r9

	CS	%rbx, %rcx
	CS	%rdx, %r8
	CS	%r9,  %r10

	movq	%rax,  0(%rsi)
	movq	%rbx,  8(%rsi)
	movq	%rcx, 16(%rsi)
	movq	%rdx, 24(%rsi)
	movq	%r8,  32(%rsi)
	movq	%r9,  40(%rsi)
	movq	%r10, 48(%rsi)
	movq	%r11, 56(%rsi)

	addq	$64, %rsi
	cmpq	%rdi, %rsi
	jne	.Lsort8_group

	popq	%rbx
	popq	%rbp
	ret

	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits
