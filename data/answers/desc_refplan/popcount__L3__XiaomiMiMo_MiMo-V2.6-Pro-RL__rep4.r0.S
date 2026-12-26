/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * SysV AMD64 ABI:  n -> rdi,  a -> rsi,  counts -> rdx
 *
 * For each of the n 64-bit words of a, the number of set bits is stored to
 * the corresponding entry of counts (64-bit signed count).
 *
 * Implementation: classic parallel (Swar) bit count in general purpose
 * registers, since POPCNT is not part of SSE2/AVX/AVX2 and must not be used.
 * Only caller-saved registers are touched, so nothing is saved to the stack.
 */

	.text
	.globl	popcount
	.type	popcount, @function
	.align	16
popcount:
	movabsq	$0x5555555555555555, %r8	/* every second bit */
	movabsq	$0x3333333333333333, %r9	/* 2-bit groups */
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10	/* nibble groups  */
	movabsq	$0x0101010101010101, %r11	/* byte-sum multiplier */

	/* n >= 1, so the loop body always executes at least once */
	.align	16
.Lloop:
	movq	(%rsi), %rax		/* v = a[i] */

	/* v = v - ((v >> 1) & 0x5555...) : 2-bit counts */
	movq	%rax, %rcx
	shrq	$1, %rcx		/* logical shift (unsigned) */
	andq	%r8, %rcx
	subq	%rcx, %rax

	/* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) : 4-bit counts */
	movq	%rax, %rcx
	andq	%r9, %rax
	shrq	$2, %rcx
	andq	%r9, %rcx
	addq	%rcx, %rax

	/* v = (v + (v >> 4)) & 0x0F0F... : byte counts */
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	/* sum the 8 byte counts into the top byte, then extract it */
	imulq	%r11, %rax		/* low 64 bits of the product */
	shrq	$56, %rax		/* total popcount (0 .. 64) */

	movq	%rax, (%rdx)		/* counts[i] = result */

	addq	$8, %rsi		/* next a element       */
	addq	$8, %rdx		/* next counts element  */
	decq	%rdi			/* one less element     */
	jne	.Lloop

	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
