	.text
	.globl	popcount
	.type	popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts
popcount:
	movabsq	$0x5555555555555555, %r8	/* mask for the 2-bit stage */
	movabsq	$0x3333333333333333, %r9	/* mask for the 4-bit stage */
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10	/* mask for the 8-bit stage */
	movabsq	$0x0101010101010101, %r11	/* multiplier summing the 8 bytes */

	.p2align 4
.Lloop:
	movq	(%rsi), %rax		/* v = a[i] */

	/* v = v - ((v >> 1) & 0x5555...) : per-2-bit counts */
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax

	/* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) : per-4-bit counts */
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rax
	andq	%r9, %rcx
	addq	%rcx, %rax

	/* v = (v + (v >> 4)) & 0x0F0F... : per-byte counts */
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	/* v = (v * 0x0101...) >> 56 : top byte is the total popcount */
	imulq	%r11, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx)		/* counts[i] = v */
	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rdi
	jne	.Lloop

	ret
	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
