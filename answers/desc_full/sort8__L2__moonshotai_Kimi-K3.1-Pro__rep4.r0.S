	.text
	.globl	sort8
	.type	sort8, @function

	/* Compare-exchange two registers into ascending signed order.
	   %rbp is used as a temporary; cmov instructions preserve flags. */
	.macro	COMPARE_SWAP lo, hi
	movq	\lo, %rbp
	cmpq	\hi, \lo
	cmovg	\hi, \lo
	cmovg	%rbp, \hi
	.endm

sort8:
	pushq	%rbp
	pushq	%rbx

	/* End address = a + n. */
	leaq	(%rsi,%rdi,8), %rdi

.Lsort8_group:
	/* Load one group of eight signed 64-bit integers. */
	movq	 0(%rsi), %rax
	movq	 8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %r8
	movq	32(%rsi), %r9
	movq	40(%rsi), %r10
	movq	48(%rsi), %r11
	movq	56(%rsi), %rbx

	/* Optimal 19-comparator sorting network for eight elements. */
	COMPARE_SWAP %rax, %rcx
	COMPARE_SWAP %rdx, %r8
	COMPARE_SWAP %r9,  %r10
	COMPARE_SWAP %r11, %rbx

	COMPARE_SWAP %rax, %rdx
	COMPARE_SWAP %rcx, %r8
	COMPARE_SWAP %r9,  %r11
	COMPARE_SWAP %r10, %rbx

	COMPARE_SWAP %rcx, %rdx
	COMPARE_SWAP %r10, %r11
	COMPARE_SWAP %rax, %r9
	COMPARE_SWAP %r8,  %rbx

	COMPARE_SWAP %rcx, %r10
	COMPARE_SWAP %rdx, %r11

	COMPARE_SWAP %rcx, %r9
	COMPARE_SWAP %r8,  %r11

	COMPARE_SWAP %rdx, %r9
	COMPARE_SWAP %r8,  %r10

	COMPARE_SWAP %r8,  %r9

	/* Store the sorted group. */
	movq	%rax,  0(%rsi)
	movq	%rcx,  8(%rsi)
	movq	%rdx, 16(%rsi)
	movq	%r8,  24(%rsi)
	movq	%r9,  32(%rsi)
	movq	%r10, 40(%rsi)
	movq	%r11, 48(%rsi)
	movq	%rbx, 56(%rsi)

	addq	$64, %rsi
	cmpq	%rdi, %rsi
	jne	.Lsort8_group

	popq	%rbx
	popq	%rbp
	ret

	.purgem	COMPARE_SWAP
	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits
