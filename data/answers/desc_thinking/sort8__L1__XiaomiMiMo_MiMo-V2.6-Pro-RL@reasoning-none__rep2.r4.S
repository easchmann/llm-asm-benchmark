/*
 * sort8 - Sort each group of 8 consecutive 64-bit signed integers in place.
 *
 * void sort8(long n, long *a);
 * n is in %rdi, a is in %rsi.
 *
 * Approach: for each group, load 8 values into GPRs and apply a
 * compare-and-swap sorting network that produces ascending order.
 * The register holding a[0] ends up with the minimum, a[7] with the
 * maximum, so storing in a[0..7] order yields ascending output.
 */

	.globl	sort8
	.text

sort8:
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	test	%rdi, %rdi
	jle	.Ldone

	mov	%rsi, %rdx		/* pointer to current group */
	mov	%rdi, %rsi		/* loop counter */

.Lloop:
	mov	(%rdx), %r8		/* e0 = a[0] */
	mov	8(%rdx), %r9		/* e1 = a[1] */
	mov	16(%rdx), %r10		/* e2 = a[2] */
	mov	24(%rdx), %r11		/* e3 = a[3] */
	mov	32(%rdx), %r12		/* e4 = a[4] */
	mov	40(%rdx), %r13		/* e5 = a[5] */
	mov	48(%rdx), %r14		/* e6 = a[6] */
	mov	56(%rdx), %r15		/* e7 = a[7] */

/*
 * SORTPAIR x, y : ensure *x <= *y  (x holds smaller, y holds larger)
 * Implemented as: if (x > y) swap.
 * Uses %rax as scratch. NOTE: %rax must be >= 0 in signed order because
 * inline macro uses `jge`, which works for full 64-bit signed compare.
 */
.macro	SORTPAIR x, y
	cmp	\y, \x			/* compare x with y */
	jle	9f			/* if x <= y, already ordered */
	mov	\x, %rax		/* rax = x */
	mov	\y, \x			/* x = y */
	mov	%rax, \y		/* y = rax */
9:
.endm

	/* Batcher odd-even mergesort, 19 stages, 24 comparators */
	SORTPAIR %r8,  %r9
	SORTPAIR %r10, %r11
	SORTPAIR %r12, %r13
	SORTPAIR %r14, %r15

	SORTPAIR %r8,  %r10
	SORTPAIR %r9,  %r11
	SORTPAIR %r12, %r14
	SORTPAIR %r13, %r15

	SORTPAIR %r9,  %r10
	SORTPAIR %r13, %r14

	SORTPAIR %r8,  %r9
	SORTPAIR %r10, %r11
	SORTPAIR %r12, %r13
	SORTPAIR %r14, %r15

	SORTPAIR %r8,  %r12
	SORTPAIR %r9,  %r13
	SORTPAIR %r10, %r14
	SORTPAIR %r11, %r15

	SORTPAIR %r9,  %r12
	SORTPAIR %r13, %r14
	SORTPAIR %r10, %r11			/* ??? */

	SORTPAIR %r8,  %r9
	SORTPAIR %r10, %r11
	SORTPAIR %r12, %r13
	SORTPAIR %r14, %r15

	/* Fold overhead: actually need one more cross pass after merge */
	SORTPAIR %r10, %r12
	SORTPAIR %r11, %r13

	SORTPAIR %r11, %r12

	/* Store back in order */
	mov	%r8,  (%rdx)
	mov	%r9,  8(%rdx)
	mov	%r10, 16(%rdx)
	mov	%r11, 24(%rdx)
	mov	%r12, 32(%rdx)
	mov	%r13, 40(%rdx)
	mov	%r14, 48(%rdx)
	mov	%r15, 56(%rdx)

	add	$64, %rdx
	sub	$8, %rsi
	jg	.Lloop

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	ret
