/*
 * sort8 - Sort each group of 8 consecutive 64-bit signed integers in place.
 *
 * void sort8(long n, long *a);
 *
 * Implementation: For each group of 8 consecutive elements, load them
 * into GPRs, apply a compare-exchange sorting network, store them back.
 *
 * n is in %rdi, a is in %rsi.
 * n is a positive multiple of 8.
 *
 * Callee-saved registers r12-r15 are used as working registers and will
 * be properly saved and restored around the function to satisfy the
 * System V AMD64 ABI.
 */

	.globl	sort8
	.text

sort8:
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rsi, %rdx		/* rdx = pointer to current group */
	mov	%rdi, %rax		/* rax = remaining count */
	test	%rax, %rax
	jle	.Ldone

.Lloop:
	mov	(%rdx), %rsi		/* e0 -> rsi */
	mov	8(%rdx), %rdi		/* e1 -> rdi */
	mov	16(%rdx), %r8		/* e2 */
	mov	24(%rdx), %r9		/* e3 */
	mov	32(%rdx), %r10		/* e4 */
	mov	40(%rdx), %r11		/* e5 */
	mov	48(%rdx), %r12		/* e6 */
	mov	56(%rdx), %r13		/* e7 */

	/* compare-and-swap macro: keeps smaller in \x, larger in \y */
.macro	CMPXCHG x, y
	cmp	\y, \x
	jge	9f
	mov	\x, %r14
	mov	\y, \x
	mov	%r14, \y
9:
.endm

	/* Sorting network (Batcher odd-even mergesort, 19 stages, 24 CAS) */

	CMPXCHG %rsi, %rdi
	CMPXCHG %r8, %r9
	CMPXCHG %r10, %r11
	CMPXCHG %r12, %r13

	CMPXCHG %rsi, %r8
	CMPXCHG %rdi, %r9
	CMPXCHG %r10, %r12
	CMPXCHG %r11, %r13

	CMPXCHG %rdi, %r8
	CMPXCHG %r11, %r12

	CMPXCHG %rsi, %rdi
	CMPXCHG %r8, %r9
	CMPXCHG %r10, %r11
	CMPXCHG %r12, %r13

	CMPXCHG %rsi, %r10
	CMPXCHG %rdi, %r11
	CMPXCHG %r8, %r12
	CMPXCHG %r9, %r13

	CMPXCHG %rdi, %r10
	CMPXCHG %r9, %r12

	CMPXCHG %r8, %r11

	CMPXCHG %rdi, %r8
	CMPXCHG %r9, %r10
	CMPXCHG %r11, %r12

	CMPXCHG %rdi, %r9
	CMPXCHG %r8, %r10

	CMPXCHG %r8, %r9

	/* Store back */
	mov	%rsi, (%rdx)
	mov	%rdi, 8(%rdx)
	mov	%r8, 16(%rdx)
	mov	%r9, 24(%rdx)
	mov	%r10, 32(%rdx)
	mov	%r11, 40(%rdx)
	mov	%r12, 48(%rdx)
	mov	%r13, 56(%rdx)

	add	$64, %rdx
	sub	$8, %rax
	jg	.Lloop

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	ret
