	.text
	.globl	sort8
	.type	sort8, @function

/*
 * void sort8(long n, long *a)
 *   rdi = n   (positive multiple of 8)
 *   rsi = a
 *
 * Sorts each consecutive group of 8 longs into ascending order
 * using a 19-comparator sorting network, implemented branch-free
 * with cmp + cmovl/cmovg.
 */

/* Compare-exchange macro: after it, reg_lo <= reg_hi */
.macro CEX lo, hi, t0, t1
	movq	\lo, \t0
	movq	\hi, \t1
	cmpq	\t1, \t0		/* compare lo vs hi */
	cmovgq	\t1, \lo		/* lo = min */
	cmovgq	\t0, \hi		/* hi = max */
.endm

sort8:
	testq	%rdi, %rdi
	jle	.Ldone

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* number of groups = n / 8 */
	movq	%rdi, %rcx
	shrq	$3, %rcx
	jz	.Lepilogue

	movq	%rsi, %rdx		/* current group pointer */

.Lgroup:
	/* load 8 elements */
	movq	 0(%rdx), %rax		/* x0 */
	movq	 8(%rdx), %rbx		/* x1 */
	movq	16(%rdx), %rbp		/* x2 */
	movq	24(%rdx), %r8		/* x3 */
	movq	32(%rdx), %r9		/* x4 */
	movq	40(%rdx), %r10		/* x5 */
	movq	48(%rdx), %r11		/* x6 */
	movq	56(%rdx), %r12		/* x7 */

	/* Layer 1: (0,1) (2,3) (4,5) (6,7) */
	CEX	%rax, %rbx, %r13, %r14
	CEX	%rbp, %r8,  %r13, %r14
	CEX	%r9,  %r10, %r13, %r14
	CEX	%r11, %r12, %r13, %r14

	/* Layer 2: (0,2) (1,3) (4,6) (5,7) */
	CEX	%rax, %rbp, %r13, %r14
	CEX	%rbx, %r8,  %r13, %r14
	CEX	%r9,  %r11, %r13, %r14
	CEX	%r10, %r12, %r13, %r14

	/* Layer 3: (1,2) (5,6) */
	CEX	%rbx, %rbp, %r13, %r14
	CEX	%r10, %r11, %r13, %r14

	/* Layer 4: (0,4) (3,7) */
	CEX	%rax, %r9,  %r13, %r14
	CEX	%r8,  %r12, %r13, %r14

	/* Layer 5: (1,5) (2,6) */
	CEX	%rbx, %r10, %r13, %r14
	CEX	%rbp, %r11, %r13, %r14

	/* Layer 6: (1,4) (3,6) */
	CEX	%rbx, %r9,  %r13, %r14
	CEX	%r8,  %r11, %r13, %r14

	/* Layer 7: (2,4) (3,5) */
	CEX	%rbp, %r9,  %r13, %r14
	CEX	%r8,  %r10, %r13, %r14

	/* Layer 8: (3,4) */
	CEX	%r8,  %r9,  %r13, %r14

	/* store back */
	movq	%rax,  0(%rdx)
	movq	%rbx,  8(%rdx)
	movq	%rbp, 16(%rdx)
	movq	%r8,  24(%rdx)
	movq	%r9,  32(%rdx)
	movq	%r10, 40(%rdx)
	movq	%r11, 48(%rdx)
	movq	%r12, 56(%rdx)

	addq	$64, %rdx
	decq	%rcx
	jnz	.Lgroup

.Lepilogue:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
.Ldone:
	ret

	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits
