	.macro COMPARE_EXCHANGE lo, hi
	movq	\lo, %rax		/* Save the original low element. */
	cmpq	\hi, \lo
	cmovg	\hi, \lo		/* low  = min(low, high) */
	cmovg	%rax, \hi		/* high = max(low, high) */
	.endm

	.text
	.globl	sort8
	.type	sort8, @function
	.p2align 4
sort8:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* rsi = current group, rdi = one byte past the end of the array. */
	leaq	(%rsi, %rdi, 8), %rdi

.Lgroup:
	/* Register assignments: r8=v0, r9=v1, ..., r15=v7. */
	movq	  0(%rsi), %r8
	movq	  8(%rsi), %r9
	movq	 16(%rsi), %r10
	movq	 24(%rsi), %r11
	movq	 32(%rsi), %r12
	movq	 40(%rsi), %r13
	movq	 48(%rsi), %r14
	movq	 56(%rsi), %r15

	COMPARE_EXCHANGE %r8,  %r9		/* {0, 1} */
	COMPARE_EXCHANGE %r10, %r11		/* {2, 3} */
	COMPARE_EXCHANGE %r12, %r13		/* {4, 5} */
	COMPARE_EXCHANGE %r14, %r15		/* {6, 7} */
	COMPARE_EXCHANGE %r8,  %r10		/* {0, 2} */
	COMPARE_EXCHANGE %r9,  %r11		/* {1, 3} */
	COMPARE_EXCHANGE %r12, %r14		/* {4, 6} */
	COMPARE_EXCHANGE %r13, %r15		/* {5, 7} */
	COMPARE_EXCHANGE %r9,  %r10		/* {1, 2} */
	COMPARE_EXCHANGE %r13, %r14		/* {5, 6} */
	COMPARE_EXCHANGE %r8,  %r12		/* {0, 4} */
	COMPARE_EXCHANGE %r11, %r15		/* {3, 7} */
	COMPARE_EXCHANGE %r9,  %r13		/* {1, 5} */
	COMPARE_EXCHANGE %r10, %r14		/* {2, 6} */
	COMPARE_EXCHANGE %r9,  %r12		/* {1, 4} */
	COMPARE_EXCHANGE %r11, %r14		/* {3, 6} */
	COMPARE_EXCHANGE %r10, %r12		/* {2, 4} */
	COMPARE_EXCHANGE %r11, %r13		/* {3, 5} */
	COMPARE_EXCHANGE %r11, %r12		/* {3, 4} */

	movq	%r8,    0(%rsi)
	movq	%r9,    8(%rsi)
	movq	%r10,  16(%rsi)
	movq	%r11,  24(%rsi)
	movq	%r12,  32(%rsi)
	movq	%r13,  40(%rsi)
	movq	%r14,  48(%rsi)
	movq	%r15,  56(%rsi)

	addq	$64, %rsi
	cmpq	%rdi, %rsi
	jne	.Lgroup

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
