/* void sort8(long n, long *a);                                     */
/*
 * Sorts each contiguous group of 8 elements in place.  Each group is
 * sorted with a Batcher odd-even mergesort sorting network (19
 * comparators) held completely in general purpose registers, so the
 * work is branch free and there are no mispredicts for any input.
 *
 * In the network the 8 elements of a group live in:
 *   a0=%r8   a1=%r9   a2=%r10  a3=%r11
 *   a4=%rax  a5=%rcx  a6=%rdx  a7=%rbx
 * %r12 is used as scratch for the conditional swap; %rsi walks over the
 * array and %rdi holds the number of remaining groups.
 *
 * The 19 comparators (sorted into 6 levels) are:
 *   (0,1)(2,3)(4,5)(6,7)                      stage 1
 *   (0,2)(1,3)(4,6)(5,7)                      stage 2
 *   (1,2)(5,6)                                stage 3
 *   (0,4)(2,6)(1,5)(3,7)                      stage 4
 *   (2,4)(3,5)                                stage 5
 *   (1,2)(3,4)(5,6)                           stage 6
 */

	.macro	minmax	low, high
	movq	\low, %r12		/* save low           */
	cmpq	\high, \low		/* signed compare     */
	cmovg	\high, \low		/* low  = min         */
	cmovg	%r12, \high		/* high = max         */
	.endm

	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	testq	%rdi, %rdi		/* nothing to do if n <= 0   */
	jle	.Lret

	pushq	%rbx			/* keep the ABI happy        */
	pushq	%r12

	shrq	$3, %rdi		/* rdi = number of groups    */

.Lgroup:
	/* ---- load one group of 8 ---- */
	movq	(%rsi), %r8		/* a0 */
	movq	8(%rsi), %r9		/* a1 */
	movq	16(%rsi), %r10		/* a2 */
	movq	24(%rsi), %r11		/* a3 */
	movq	32(%rsi), %rax		/* a4 */
	movq	40(%rsi), %rcx		/* a5 */
	movq	48(%rsi), %rdx		/* a6 */
	movq	56(%rsi), %rbx		/* a7 */

	/* ---- sorting network ---- */
	/* stage 1 */
	minmax	%r8, %r9		/* (0,1) */
	minmax	%r10, %r11		/* (2,3) */
	minmax	%rax, %rcx		/* (4,5) */
	minmax	%rdx, %rbx		/* (6,7) */

	/* stage 2 */
	minmax	%r8, %r10		/* (0,2) */
	minmax	%r9, %r11		/* (1,3) */
	minmax	%rax, %rdx		/* (4,6) */
	minmax	%rcx, %rbx		/* (5,7) */

	/* stage 3 */
	minmax	%r9, %r10		/* (1,2) */
	minmax	%rcx, %rdx		/* (5,6) */

	/* stage 4 */
	minmax	%r8, %rax		/* (0,4) */
	minmax	%r10, %rdx		/* (2,6) */
	minmax	%r9, %rcx		/* (1,5) */
	minmax	%r11, %rbx		/* (3,7) */

	/* stage 5 */
	minmax	%r10, %rax		/* (2,4) */
	minmax	%r11, %rcx		/* (3,5) */

	/* stage 6 */
	minmax	%r9, %r10		/* (1,2) */
	minmax	%r11, %rax		/* (3,4) */
	minmax	%rcx, %rdx		/* (5,6) */

	/* ---- store the sorted group ---- */
	movq	%r8, (%rsi)
	movq	%r9, 8(%rsi)
	movq	%r10, 16(%rsi)
	movq	%r11, 24(%rsi)
	movq	%rax, 32(%rsi)
	movq	%rcx, 40(%rsi)
	movq	%rdx, 48(%rsi)
	movq	%rbx, 56(%rsi)

	addq	$64, %rsi
	decq	%rdi
	jnz	.Lgroup

	popq	%r12
	popq	%rbx
.Lret:
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
