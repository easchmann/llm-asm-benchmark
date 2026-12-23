	.text
	.globl	sort8
	.type	sort8, @function

/* Branchless compare-exchange: \ra = min(\ra,\rb), \rb = max(\ra,\rb) */
.macro CE ra, rb
	movq	\ra, %rcx
	cmpq	\rb, \ra		/* compare \ra - \rb		*/
	cmovg	\rb, \ra		/* if \ra > \rb: \ra = \rb	*/
	cmovg	%rcx, \rb		/* if \ra > \rb: \rb = old \ra	*/
.endm

/* rdi = n, rsi = a (n > 0, n multiple of 8) */
sort8:
	pushq	%r12			/* save callee-saved registers	*/
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(%rsi,%rdi,8), %rax	/* end = a + n */
1:
	cmpq	%rax, %rsi
	jae	2f

	movq	0(%rsi),  %r8		/* v0 */
	movq	8(%rsi),  %r9		/* v1 */
	movq	16(%rsi), %r10		/* v2 */
	movq	24(%rsi), %r11		/* v3 */
	movq	32(%rsi), %r12		/* v4 */
	movq	40(%rsi), %r13		/* v5 */
	movq	48(%rsi), %r14		/* v6 */
	movq	56(%rsi), %r15		/* v7 */

	/* optimal 19-comparator sorting network for 8 inputs */
	CE	%r8,  %r10		/* (0,2) */
	CE	%r9,  %r11		/* (1,3) */
	CE	%r12, %r14		/* (4,6) */
	CE	%r13, %r15		/* (5,7) */
	CE	%r8,  %r12		/* (0,4) */
	CE	%r9,  %r13		/* (1,5) */
	CE	%r10, %r14		/* (2,6) */
	CE	%r11, %r15		/* (3,7) */
	CE	%r8,  %r9		/* (0,1) */
	CE	%r10, %r11		/* (2,3) */
	CE	%r12, %r13		/* (4,5) */
	CE	%r14, %r15		/* (6,7) */
	CE	%r10, %r12		/* (2,4) */
	CE	%r11, %r13		/* (3,5) */
	CE	%r9,  %r12		/* (1,4) */
	CE	%r11, %r14		/* (3,6) */
	CE	%r9,  %r10		/* (1,2) */
	CE	%r11, %r12		/* (3,4) */
	CE	%r13, %r14		/* (5,6) */

	movq	%r8,  0(%rsi)
	movq	%r9,  8(%rsi)
	movq	%r10, 16(%rsi)
	movq	%r11, 24(%rsi)
	movq	%r12, 32(%rsi)
	movq	%r13, 40(%rsi)
	movq	%r14, 48(%rsi)
	movq	%r15, 56(%rsi)

	addq	$64, %rsi
	jmp	1b
2:
	popq	%r15			/* restore callee-saved regs	*/
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
