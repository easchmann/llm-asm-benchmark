/* void sort8(long n, long *a)
 * Sorts each consecutive group of 8 signed 64-bit longs in place.
 * SysV AMD64: rdi = n, rsi = a.
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* CE x, y : compare-exchange so that x = min(x,y), y = max(x,y)
 * Uses %r12 as temporary. Flags from cmp survive cmov instructions.
 */
	.macro CE x, y
	mov	\x, %r12
	cmp	\y, \x			/* flags = x - y */
	cmovg	\y, \x			/* if x > y: x = y  (min) */
	cmovg	%r12, \y		/* if x > y: y = old x (max) */
	.endm

sort8:
	push	%rbx
	push	%r12

	shr	$3, %rdi		/* rdi = number of 8-element groups */
	jz	.Ldone

.Lgroup:
	mov	(%rsi),    %rax
	mov	8(%rsi),   %rcx
	mov	16(%rsi),  %rdx
	mov	24(%rsi),  %r8
	mov	32(%rsi),  %r9
	mov	40(%rsi),  %r10
	mov	48(%rsi),  %r11
	mov	56(%rsi),  %rbx

	/* Batcher odd-even merge sort network, 8 inputs, 19 comparators, depth 6 */
	/* Layer 1 */
	CE	%rax, %rcx
	CE	%rdx, %r8
	CE	%r9,  %r10
	CE	%r11, %rbx
	/* Layer 2 */
	CE	%rax, %rdx
	CE	%rcx, %r8
	CE	%r9,  %r11
	CE	%r10, %rbx
	/* Layer 3 */
	CE	%rcx, %rdx
	CE	%r10, %r11
	/* Layer 4 */
	CE	%rax, %r9
	CE	%rcx, %r10
	CE	%rdx, %r11
	CE	%r8,  %rbx
	/* Layer 5 */
	CE	%rdx, %r9
	CE	%r8,  %r10
	/* Layer 6 */
	CE	%rcx, %rdx
	CE	%r8,  %r9
	CE	%r10, %r11

	mov	%rax, (%rsi)
	mov	%rcx, 8(%rsi)
	mov	%rdx, 16(%rsi)
	mov	%r8,  24(%rsi)
	mov	%r9,  32(%rsi)
	mov	%r10, 40(%rsi)
	mov	%r11, 48(%rsi)
	mov	%rbx, 56(%rsi)

	add	$64, %rsi
	dec	%rdi
	jnz	.Lgroup

.Ldone:
	pop	%r12
	pop	%rbx
	ret

	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
