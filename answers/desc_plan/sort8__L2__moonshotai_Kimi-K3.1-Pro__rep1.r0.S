	.text
	.globl	sort8
	.type	sort8, @function

	/* Ascending signed compare-exchange of two registers, using R12 as
	   temporary storage.  Both conditional moves use the same flags. */
	.macro	COMPARE_EXCHANGE u, v
	movq	\u, %r12
	cmpq	\v, \u
	cmovg	\v, \u
	cmovg	%r12, \v
	.endm

sort8:
	/* Defensively handle nonpositive n and inputs without a full group. */
	testq	%rdi, %rdi
	jle	.Lreturn
	shrq	$3, %rdi
	jz	.Lreturn

	pushq	%rbx
	pushq	%r12

.Lgroup_loop:
	/* x0 ... x7 = RAX, RCX, RDX, R8, R9, R10, R11, RBX. */
	movq	 0(%rsi), %rax
	movq	 8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %r8
	movq	32(%rsi), %r9
	movq	40(%rsi), %r10
	movq	48(%rsi), %r11
	movq	56(%rsi), %rbx

	/* (0,1), (2,3), (4,5), (6,7) */
	COMPARE_EXCHANGE %rax, %rcx
	COMPARE_EXCHANGE %rdx, %r8
	COMPARE_EXCHANGE %r9,  %r10
	COMPARE_EXCHANGE %r11, %rbx

	/* (0,2), (1,3), (4,6), (5,7) */
	COMPARE_EXCHANGE %rax, %rdx
	COMPARE_EXCHANGE %rcx, %r8
	COMPARE_EXCHANGE %r9,  %r11
	COMPARE_EXCHANGE %r10, %rbx

	/* (1,2), (5,6), (0,4), (3,7) */
	COMPARE_EXCHANGE %rcx, %rdx
	COMPARE_EXCHANGE %r10, %r11
	COMPARE_EXCHANGE %rax, %r9
	COMPARE_EXCHANGE %r8,  %rbx

	/* (1,5), (2,6) */
	COMPARE_EXCHANGE %rcx, %r10
	COMPARE_EXCHANGE %rdx, %r11

	/* (1,4), (3,6) */
	COMPARE_EXCHANGE %rcx, %r9
	COMPARE_EXCHANGE %r8,  %r11

	/* (2,4), (3,5) */
	COMPARE_EXCHANGE %rdx, %r9
	COMPARE_EXCHANGE %r8,  %r10

	/* (3,4) */
	COMPARE_EXCHANGE %r8, %r9

	movq	%rax,  0(%rsi)
	movq	%rcx,  8(%rsi)
	movq	%rdx, 16(%rsi)
	movq	%r8,  24(%rsi)
	movq	%r9,  32(%rsi)
	movq	%r10, 40(%rsi)
	movq	%r11, 48(%rsi)
	movq	%rbx, 56(%rsi)

	addq	$64, %rsi
	decq	%rdi
	jnz	.Lgroup_loop

	popq	%r12
	popq	%rbx
.Lreturn:
	ret

	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits
