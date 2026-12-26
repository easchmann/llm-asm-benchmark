	.text
	.globl	popcount
	.type	popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts
# Counts set bits of each a[i] with the shift-and-mask SWAR method
# (POPCNT is not part of SSE2/AVX/AVX2), storing the result in counts[i].
# Uses only caller-saved registers: rdi, rsi, rdx, rax, rcx, r8-r11.

popcount:
	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	movabsq	$0x0101010101010101, %r11

.Lloop:
	movq	(%rsi), %rax		# v = a[i]

	# v = v - ((v >> 1) & 0x5555...)	(2-bit partial counts)
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)	(4-bit counts)
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rax
	andq	%r9, %rcx
	addq	%rcx, %rax

	# v = (v + (v >> 4)) & 0x0F0F...	(8-bit counts)
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	# sum the 8 byte counts into the top byte, then extract it
	imulq	%r11, %rax		# low 64 bits of product
	shrq	$56, %rax		# total popcount (0..64)

	movq	%rax, (%rdx)		# counts[i] = result

	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rdi
	jnz	.Lloop

	ret

	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
