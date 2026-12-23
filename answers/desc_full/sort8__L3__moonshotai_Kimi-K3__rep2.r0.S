/*
 * void sort8(long n, long *a)
 *
 *   rdi = n   (positive multiple of 8)
 *   rsi = a   (array of n 64-bit signed integers)
 *
 * Sorts each consecutive group of 8 elements into ascending order,
 * in place, using the optimal 19-comparator sorting network for
 * 8 inputs:
 *
 *   stage 1: (0,2) (1,3) (4,6) (5,7)
 *   stage 2: (0,4) (1,5) (2,6) (3,7)
 *   stage 3: (0,1) (2,3) (4,5) (6,7)
 *   stage 4: (2,4) (3,5)
 *   stage 5: (1,4) (3,6)
 *   stage 6: (1,2) (3,4) (5,6)
 *
 * System V calling convention; no external calls.
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* Signed compare-exchange: afterwards \ra = min(\ra,\rb),
   \rb = max(\ra,\rb).  Clobbers %rax. */
.macro CE ra, rb
	movq	\ra, %rax
	cmpq	\rb, \ra
	cmovgq	\rb, \ra
	cmovgq	%rax, \rb
.endm

sort8:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* element registers:
	   x0=%r8   x1=%r9   x2=%r10  x3=%r11
	   x4=%r12  x5=%r13  x6=%r14  x7=%r15      temp = %rax */

.Lnext_group:
	movq	  0(%rsi), %r8
	movq	  8(%rsi), %r9
	movq	 16(%rsi), %r10
	movq	 24(%rsi), %r11
	movq	 32(%rsi), %r12
	movq	 40(%rsi), %r13
	movq	 48(%rsi), %r14
	movq	 56(%rsi), %r15

	/* stage 1 */
	CE %r8,  %r10			/* (0,2) */
	CE %r9,  %r11			/* (1,3) */
	CE %r12, %r14			/* (4,6) */
	CE %r13, %r15			/* (5,7) */
	/* stage 2 */
	CE %r8,  %r12			/* (0,4) */
	CE %r9,  %r13			/* (1,5) */
	CE %r10, %r14			/* (2,6) */
	CE %r11, %r15			/* (3,7) */
	/* stage 3 */
	CE %r8,  %r9			/* (0,1) */
	CE %r10, %r11			/* (2,3) */
	CE %r12, %r13			/* (4,5) */
	CE %r14, %r15			/* (6,7) */
	/* stage 4 */
	CE %r10, %r12			/* (2,4) */
	CE %r11, %r13			/* (3,5) */
	/* stage 5 */
	CE %r9,  %r12			/* (1,4) */
	CE %r11, %r14			/* (3,6) */
	/* stage 6 */
	CE %r9,  %r10			/* (1,2) */
	CE %r11, %r12			/* (3,4) */
	CE %r13, %r14			/* (5,6) */

	movq	%r8,   0(%rsi)
	movq	%r9,   8(%rsi)
	movq	%r10, 16(%rsi)
	movq	%r11, 24(%rsi)
	movq	%r12, 32(%rsi)
	movq	%r13, 40(%rsi)
	movq	%r14, 48(%rsi)
	movq	%r15, 56(%rsi)

	addq	$64, %rsi		/* advance to next group of 8 */
	subq	$8,  %rdi
	jnz	.Lnext_group

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits
