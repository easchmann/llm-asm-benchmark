/*  popcount(long n, const unsigned long *a, long *counts)
 *
 *  System V AMD64 ABI:  n in rdi, a in rsi, counts in rdx.
 *
 *  Kernighan bit-clearing is replaced by the classic SWAR divide-and-conquer
 *  population count, done in general-purpose registers (POPCNT is not part of
 *  SSE2/AVX/AVX2, and the plan calls for this style).  Only caller-saved
 *  registers are used, so nothing has to be saved/reloaded and no stack frame
 *  is created.
 */

	.text
	.globl	popcount
	.type	popcount, @function
	.align	16
popcount:
	movabsq	$0x5555555555555555, %r8	/* mask 0101...  : 2-bit groups   */
	movabsq	$0x3333333333333333, %r9	/* mask 0011...  : 4-bit groups   */
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10	/* mask 00001111 : 8-bit groups   */
	movabsq	$0x0101010101010101, %r11	/* sum-bytewise multiplier       */

	testq	%rdi, %rdi		/* n >= 1 by contract, but stay safe */
	jle	.Ldone

	.align	16
.Lloop:
	movq	(%rsi), %rax		/* v = a[i]                            */

	/* v = v - ((v >> 1) & 0x5555...)  -> counts in each 2-bit field      */
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax

	/* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) -> 4-bit field counts  */
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax

	/* v = (v + (v >> 4)) & 0x0F0F...  -> 8-bit field counts              */
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	/* v * 0x0101... adds all byte counts into the top byte               */
	imulq	%r11, %rax
	shrq	$56, %rax		/* logical shift: total in rax (0..64) */

	movq	%rax, (%rdx)		/* counts[i] = c                       */

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop

.Ldone:
	ret

	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
