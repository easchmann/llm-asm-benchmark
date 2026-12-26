/* void popcount(long n, const unsigned long *a, long *counts)
 *
 * n      -> %rdi
 * a      -> %rsi
 * counts -> %rdx
 *
 * Per element, counts the set bits with the SWAR shift-and-mask method
 * (POPCNT is not part of SSE2/AVX/AVX2), using only caller-saved
 * registers.  Masks live in %r8-%r11, the current value in %rax,
 * %rcx is a temporary.  %rsi/%rdx advance by 8 per element and %rdi
 * counts down; n >= 1, so the loop test sits at the bottom. */

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	movabsq	$0x0101010101010101, %r11

.Lloop:
	movq	(%rsi), %rax		/* v = a[i] */

	/* v = v - ((v >> 1) & 0x5555555555555555)   -> 2-bit counts */
	movq	%rax, %rcx
	shrq	$1, %rcx		/* logical: count the top bit too */
	andq	%r8, %rcx
	subq	%rcx, %rax

	/* v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333) */
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax		/* -> 4-bit counts */

	/* v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F   -> per-byte counts */
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	/* v = (v * 0x0101010101010101) >> 56
	 * each byte is <= 8 so the sum (<= 64) lands whole in the top byte */
	imulq	%r11, %rax		/* low 64 bits of the product */
	shrq	$56, %rax

	movq	%rax, (%rdx)		/* counts[i] = c */
	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rdi
	jne	.Lloop
	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
