	.text
	.globl	sort8
	.type	sort8, @function

/* Compare-exchange the signed 64-bit values in registers \p and \q. */
	.macro	COMPARE_EXCHANGE p, q
	movq	\p, %rbp		/* Save the original value of p. */
	cmpq	\q, \p			/* Set flags for signed p - q. */
	cmovg	\q, \p			/* If p > q: p = q. */
	cmovg	%rbp, \q		/* If p > q: q = original p. */
	.endm

	.p2align	4
sort8:
	pushq	%rbx
	pushq	%rbp

	shrq	$3, %rdi		/* rdi = number of eight-element groups. */

.Lgroup_loop:
	/* Load v[0] through v[7]. */
	movq	  0(%rsi), %rax
	movq	  8(%rsi), %rcx
	movq	 16(%rsi), %rdx
	movq	 24(%rsi), %r8
	movq	 32(%rsi), %r9
	movq	 40(%rsi), %r10
	movq	 48(%rsi), %r11
	movq	 56(%rsi), %rbx

	/* Apply the 19-stage sorting network in the specified order. */
	COMPARE_EXCHANGE %rax, %rcx	/* (0, 1) */
	COMPARE_EXCHANGE %rdx, %r8	/* (2, 3) */
	COMPARE_EXCHANGE %r9,  %r10	/* (4, 5) */
	COMPARE_EXCHANGE %r11, %rbx	/* (6, 7) */
	COMPARE_EXCHANGE %rax, %rdx	/* (0, 2) */
	COMPARE_EXCHANGE %rcx, %r8	/* (1, 3) */
	COMPARE_EXCHANGE %r9,  %r11	/* (4, 6) */
	COMPARE_EXCHANGE %r10, %rbx	/* (5, 7) */
	COMPARE_EXCHANGE %rcx, %rdx	/* (1, 2) */
	COMPARE_EXCHANGE %r10, %r11	/* (5, 6) */
	COMPARE_EXCHANGE %rax, %r9	/* (0, 4) */
	COMPARE_EXCHANGE %r8,  %rbx	/* (3, 7) */
	COMPARE_EXCHANGE %rcx, %r10	/* (1, 5) */
	COMPARE_EXCHANGE %rdx, %r11	/* (2, 6) */
	COMPARE_EXCHANGE %rcx, %r9	/* (1, 4) */
	COMPARE_EXCHANGE %r8,  %r11	/* (3, 6) */
	COMPARE_EXCHANGE %rdx, %r9	/* (2, 4) */
	COMPARE_EXCHANGE %r8,  %r10	/* (3, 5) */
	COMPARE_EXCHANGE %r8,  %r9	/* (3, 4) */

	/* Store the sorted group. */
	movq	%rax,   0(%rsi)
	movq	%rcx,   8(%rsi)
	movq	%rdx,  16(%rsi)
	movq	%r8,   24(%rsi)
	movq	%r9,   32(%rsi)
	movq	%r10,  40(%rsi)
	movq	%r11,  48(%rsi)
	movq	%rbx,  56(%rsi)

	addq	$64, %rsi
	decq	%rdi
	jnz	.Lgroup_loop

	popq	%rbp
	popq	%rbx
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
