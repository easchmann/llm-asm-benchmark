/* popcount.S
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V calling convention:
 *   rdi = n, rsi = a, rdx = counts
 *
 * For each 64-bit element a[i], counts[i] receives the number of
 * one bits in a[i], using the SWAR shift-and-mask algorithm in
 * general purpose registers (POPCNT is not part of SSE2/AVX/AVX2).
 *
 * Only caller-saved registers are used; no stack frame is needed.
 */

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	/* Load the masks / multiplier once (64-bit immediates). */
	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	movabsq	$0x0101010101010101, %r11

	testq	%rdi, %rdi
	jle	.Ldone

.Lloop:
	movq	(%rsi), %rax		/* v = a[i] */

	/* v = v - ((v >> 1) & 0x5555...)  -> 2-bit field counts */
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax

	/* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) -> 4-bit counts */
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rax
	andq	%r9, %rcx
	addq	%rcx, %rax

	/* v = (v + (v >> 4)) & 0x0F0F... -> 8-bit byte counts */
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	/* Sum all byte counts into the top byte, then extract it. */
	imulq	%r11, %rax		/* low 64 bits of v * 0x0101... */
	shrq	$56, %rax		/* rax = total number of 1 bits (0..64) */

	movq	%rax, (%rdx)		/* counts[i] = popcount(a[i]) */

	addq	$8, %rsi		/* advance a */
	addq	$8, %rdx		/* advance counts */
	decq	%rdi			/* --n */
	jne	.Lloop

.Ldone:
	ret
	.size	popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
