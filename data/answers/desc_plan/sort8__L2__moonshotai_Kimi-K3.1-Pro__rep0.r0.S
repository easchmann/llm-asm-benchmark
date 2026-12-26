	.text

	/* Keep the smaller signed value in \lo and the larger in \hi. */
	.macro CE lo, hi
	movq	\lo, %r12
	cmpq	\hi, \lo
	cmovg	\hi, \lo
	cmovg	%r12, \hi
	.endm

	.globl	sort8
	.type	sort8, @function
	.p2align 4
sort8:
	/* Return safely for nonpositive n or fewer than eight elements. */
	testq	%rdi, %rdi
	jle	.Lreturn
	movq	%rdi, %rax
	andq	$-8, %rax		/* 8 * floor(n / 8) */
	je	.Lreturn

	/* rdi = one byte past the last complete group. */
	leaq	(%rsi,%rax,8), %rdi

	pushq	%rbx
	pushq	%r12

	.p2align 4
.Lgroup:
	movq	  0(%rsi), %rax		/* element 0 */
	movq	  8(%rsi), %rcx		/* element 1 */
	movq	 16(%rsi), %rdx		/* element 2 */
	movq	 24(%rsi), %r8		/* element 3 */
	movq	 32(%rsi), %r9		/* element 4 */
	movq	 40(%rsi), %r10		/* element 5 */
	movq	 48(%rsi), %r11		/* element 6 */
	movq	 56(%rsi), %rbx		/* element 7 */

	/* Stage 1 */
	CE	%rax, %rdx		/* (0,2) */
	CE	%rcx, %r8		/* (1,3) */
	CE	%r9,  %r11		/* (4,6) */
	CE	%r10, %rbx		/* (5,7) */

	/* Stage 2 */
	CE	%rax, %r9		/* (0,4) */
	CE	%rcx, %r10		/* (1,5) */
	CE	%rdx, %r11		/* (2,6) */
	CE	%r8,  %rbx		/* (3,7) */

	/* Stage 3 */
	CE	%rax, %rcx		/* (0,1) */
	CE	%rdx, %r8		/* (2,3) */
	CE	%r9,  %r10		/* (4,5) */
	CE	%r11, %rbx		/* (6,7) */

	/* Stage 4 */
	CE	%rdx, %r9		/* (2,4) */
	CE	%r8,  %r10		/* (3,5) */

	/* Stage 5 */
	CE	%rcx, %r9		/* (1,4) */
	CE	%r8,  %r11		/* (3,6) */

	/* Stage 6 */
	CE	%rcx, %rdx		/* (1,2) */
	CE	%r8,  %r9		/* (3,4) */
	CE	%r10, %rbx		/* (5,6) */

	movq	%rax,   0(%rsi)
	movq	%rcx,   8(%rsi)
	movq	%rdx,  16(%rsi)
	movq	%r8,   24(%rsi)
	movq	%r9,   32(%rsi)
	movq	%r10,  40(%rsi)
	movq	%r11,  48(%rsi)
	movq	%rbx,  56(%rsi)

	addq	$64, %rsi
	cmpq	%rdi, %rsi
	jne	.Lgroup

	popq	%r12
	popq	%rbx
.Lreturn:
	ret
	.size	sort8, .-sort8

	.purgem	CE

	.section .note.GNU-stack,"",@progbits
