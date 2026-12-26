/* sort8(long n, long *a) -- sort each consecutive group of 8 longs
 * into ascending order, in place.  n is a positive multiple of 8.
 *
 * System V AMD64 ABI: n = %rdi, a = %rsi.
 *
 * Branchless 19-comparator optimal sorting network for 8 inputs
 * (each compare-exchange = cmp + 2 x cmovg, no jumps):
 *   (0,2)(1,3)(4,6)(5,7)
 *   (0,4)(1,5)(2,6)(3,7)
 *   (0,1)(2,3)(4,5)(6,7)
 *   (2,4)(3,5)
 *   (1,4)(3,6)
 *   (1,2)(3,4)(5,6)
 *
 * Register use inside the loop:
 *   e0=%rax  e1=%rcx  e2=%rdx  e3=%r8
 *   e4=%r9   e5=%r10  e6=%r11  e7=%rbx
 *   temp = %r12, group counter = %rdi, array pointer = %rsi
 */

	.text
	.globl	sort8
	.type	sort8, @function

	/* compare-exchange (signed): \a <- min(\a,\b), \b <- max(\a,\b) */
	.macro	CE a, b
	mov	\a, %r12
	cmp	\b, \a
	cmovg	\b, \a
	cmovg	%r12, \b
	.endm

sort8:
	push	%rbx
	push	%r12
	shr	$3, %rdi		/* group counter = n / 8  (>= 1) */

.Lgroup:
	mov	0(%rsi), %rax
	mov	8(%rsi), %rcx
	mov	16(%rsi), %rdx
	mov	24(%rsi), %r8
	mov	32(%rsi), %r9
	mov	40(%rsi), %r10
	mov	48(%rsi), %r11
	mov	56(%rsi), %rbx

	CE	%rax, %rdx		/* (0,2) */
	CE	%rcx, %r8		/* (1,3) */
	CE	%r9, %r11		/* (4,6) */
	CE	%r10, %rbx		/* (5,7) */

	CE	%rax, %r9		/* (0,4) */
	CE	%rcx, %r10		/* (1,5) */
	CE	%rdx, %r11		/* (2,6) */
	CE	%r8, %rbx		/* (3,7) */

	CE	%rax, %rcx		/* (0,1) */
	CE	%rdx, %r8		/* (2,3) */
	CE	%r9, %r10		/* (4,5) */
	CE	%r11, %rbx		/* (6,7) */

	CE	%rdx, %r9		/* (2,4) */
	CE	%r8, %r10		/* (3,5) */

	CE	%rcx, %r9		/* (1,4) */
	CE	%r8, %r11		/* (3,6) */

	CE	%rcx, %rdx		/* (1,2) */
	CE	%r8, %r9		/* (3,4) */
	CE	%r10, %r11		/* (5,6)  -- e5=%r10, e6=%r11 */

	mov	%rax, 0(%rsi)
	mov	%rcx, 8(%rsi)
	mov	%rdx, 16(%rsi)
	mov	%r8, 24(%rsi)
	mov	%r9, 32(%rsi)
	mov	%r10, 40(%rsi)
	mov	%r11, 48(%rsi)
	mov	%rbx, 56(%rsi)

	add	$64, %rsi		/* advance to next group of 8 */
	dec	%rdi
	jne	.Lgroup

	pop	%r12
	pop	%rbx
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
