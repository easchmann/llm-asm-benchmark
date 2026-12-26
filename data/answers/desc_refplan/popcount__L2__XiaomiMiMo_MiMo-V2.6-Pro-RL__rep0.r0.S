/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64: n = %rdi, a = %rsi, counts = %rdx
 *
 * counts[i] = number of set bits in a[i], for 0 <= i < n.
 *
 * Uses the SWAR "shift-and-mask" population count in general purpose
 * registers (POPCNT is not part of SSE2/AVX/AVX2, so it is not used).
 */

	.text
	.globl	popcount
	.type	popcount, @function
	.p2align 4
popcount:
	/* Pre-load the 64-bit constants (each is bigger than a sign-extended
	 * 32-bit immediate, so a movabs is required). */
	movabs	$0x5555555555555555, %r8	/* mask for 2-bit groups  */
	movabs	$0x3333333333333333, %r9	/* mask for 4-bit groups  */
	movabs	$0x0F0F0F0F0F0F0F0F, %r10	/* mask for 8-bit groups  */
	movabs	$0x0101010101010101, %r11	/* sum multiplier        */

	/* n >= 1, so the loop body always executes at least once. */
.Lloop:
	mov	(%rsi), %rax			/* v = a[i]               */

	/* v = v - ((v >> 1) & 0x5555..) : counts per 2 bits */
	mov	%rax, %rcx
	shr	%rcx				/* logical shift (unsigned) */
	and	%r8, %rcx
	sub	%rcx, %rax			/* rax = rax - rcx        */

	/* v = (v & 0x3333..) + ((v >> 2) & 0x3333..) : counts per 4 bits */
	mov	%rax, %rcx
	shr	$2, %rcx
	and	%r9, %rcx
	and	%r9, %rax
	add	%rcx, %rax

	/* v = (v + (v >> 4)) & 0x0F0F.. : counts per 8 bits */
	mov	%rax, %rcx
	shr	$4, %rcx
	add	%rcx, %rax
	and	%r10, %rax

	/* v = (v * 0x0101..) >> 56 : sum of the 8 byte counts in the top byte */
	imul	%r11, %rax
	shr	$56, %rax

	mov	%rax, (%rdx)			/* counts[i] = v          */

	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jnz	.Lloop

	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
