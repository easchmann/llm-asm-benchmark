/* sort8(long n, long *a) -- sort each consecutive group of 8 longs
 * ascending, in place.  n is a positive multiple of 8.
 *
 * Uses a 19-comparator sorting network (optimal for 8 inputs),
 * fully branchless: each compare-exchange is cmp + 2 x cmovg.
 *
 * Sorting network layers:
 *   (0,2)(1,3)(4,6)(5,7)
 *   (0,4)(1,5)(2,6)(3,7)
 *   (0,1)(2,3)(4,5)(6,7)
 *   (2,4)(3,5)
 *   (1,4)(3,6)
 *   (1,2)(3,4)(5,6)
 *
 * Register use inside the loop:
 *   e0 = %rax   e1 = %rcx   e2 = %rdx   e3 = %r8
 *   e4 = %r9    e5 = %r10   e6 = %r11   e7 = %rbx
 *   temp = %r12, group counter = %rsi, pointer = %rdi
 */

	.text
	.globl	sort8
	.type	sort8, @function

	/* compare-exchange: %a <- min(a,b), %b <- max(a,b) */
	.macro	CE a, b
	cmp	\b, \a
	mov	\a, %r12
	cmovg	\b, \a
	cmovg	%r12, \b
	.endm

sort8:
	push	%rbx
	push	%r12
	shr	$3, %rsi		/* n /= 8: number of groups (>= 1) */

.Lgroup:
	mov	0(%rdi), %rax
	mov	8(%rdi), %rcx
	mov	16(%rdi), %rdx
	mov	24(%rdi), %r8
	mov	32(%rdi), %r9
	mov	40(%rdi), %r10
	mov	48(%rdi), %r11
	mov	56(%rdi), %rbx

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
	CE	%r10, %rbx		/* (5,6) */

	mov	%rax, 0(%rdi)
	mov	%rcx, 8(%rdi)
	mov	%rdx, 16(%rdi)
	mov	%r8, 24(%rdi)
	mov	%r9, 32(%rdi)
	mov	%r10, 40(%rdi)
	mov	%r11, 48(%rdi)
	mov	%rbx, 56(%rdi)

	add	$64, %rdi		/* next group of 8 */
	dec	%rsi
	jne	.Lgroup

	pop	%r12
	pop	%rbx
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
