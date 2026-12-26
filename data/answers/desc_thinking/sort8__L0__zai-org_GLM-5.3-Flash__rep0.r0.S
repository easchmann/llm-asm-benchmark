/* sort8.S
 *
 * void sort8(long n, long *a)
 *
 * Sorts each group of 8 consecutive longs in place using the fixed
 * 19-comparator sorting network given in the problem statement. The
 * comparator sequence is applied exactly in NET order to every group
 * of 8 elements. Comparators are compare-exchanges kept in registers,
 * done branchlessly with cmov (no branches inside the network), so
 * there are no mispredicts. No functions are called.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 */

	.text
	.p2align 4
	.globl	sort8
	.type	sort8, @function

/* Branchless ascending compare-exchange of registers a and b.
 * Clobbers %rax; a and b must not be %rax. Result: a <= b. */
.macro CSWAP a, b
	mov	\a, %rax
	cmp	\b, \a		 /* flags <- a - b, "greater" <=> a > b */
	cmovg	\b, \a		 /* if a > b: a = old b */
	cmovg	%rax, \b	 /* if a > b: b = old a */
.endm

sort8:
	/* %rdi = n, %rsi = a */
	push	%rbx
	push	%r12
	push	%r13

	mov	%rdi, %rax
	shr	$3, %rax	 /* groups = n / 8 (n is a positive multiple of 8) */
	test	%rax, %rax
	je	.Ldone
	mov	%rax, %rdi	 /* loop counter: number of groups */

	.p2align 4
.Lloop:
	mov	(%rsi),		%rdx	 /* v0 */
	mov	8(%rsi),	%r8	 /* v1 */
	mov	16(%rsi),	%r9	 /* v2 */
	mov	24(%rsi),	%r10	 /* v3 */
	mov	32(%rsi),	%r11	 /* v4 */
	mov	40(%rsi),	%rbx	 /* v5 */
	mov	48(%rsi),	%r12	 /* v6 */
	mov	56(%rsi),	%r13	 /* v7 */

	/* 19 comparators, exactly in NET order */
	CSWAP	%rdx, %r8		 /* (0,1) */
	CSWAP	%r9,  %r10		 /* (2,3) */
	CSWAP	%r11, %rbx		 /* (4,5) */
	CSWAP	%r12, %r13		 /* (6,7) */
	CSWAP	%rdx, %r9		 /* (0,2) */
	CSWAP	%r8,  %r10		 /* (1,3) */
	CSWAP	%r11, %r12		 /* (4,6) */
	CSWAP	%rbx, %r13		 /* (5,7) */
	CSWAP	%r8,  %r9		 /* (1,2) */
	CSWAP	%rbx, %r12		 /* (5,6) */
	CSWAP	%rdx, %r11		 /* (0,4) */
	CSWAP	%r10, %r13		 /* (3,7) */
	CSWAP	%r8,  %rbx		 /* (1,5) */
	CSWAP	%r9,  %r12		 /* (2,6) */
	CSWAP	%r8,  %r11		 /* (1,4) */
	CSWAP	%r10, %r12		 /* (3,6) */
	CSWAP	%r9,  %r11		 /* (2,4) */
	CSWAP	%r10, %rbx		 /* (3,5) */
	CSWAP	%r10, %r11		 /* (3,4) */

	mov	%rdx,	(%rsi)
	mov	%r8,	8(%rsi)
	mov	%r9,	16(%rsi)
	mov	%r10,	24(%rsi)
	mov	%r11,	32(%rsi)
	mov	%rbx,	40(%rsi)
	mov	%r12,	48(%rsi)
	mov	%r13,	56(%rsi)

	add	$64, %rsi
	dec	%rdi
	jnz	.Lloop

.Ldone:
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	sort8, .-sort8
	.section .note.GNU-stack,"",@progbits
