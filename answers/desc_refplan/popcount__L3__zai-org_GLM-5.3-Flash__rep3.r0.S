# void popcount(long n, const unsigned long *a, long *counts)
# System V x86-64, GNU assembler, AT&T syntax.
# Counts the set bits of each 64-bit element of a into counts,
# using the shift-and-mask method in general-purpose registers
# (POPCNT is not part of SSE2/AVX/AVX2, so it is not used).

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# %rdi = n, %rsi = a, %rdx = counts
	movabsq	$0x5555555555555555, %r8	# mask 01 per 2 bits
	movabsq	$0x3333333333333333, %r9	# mask 0011 per 4 bits
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10	# mask 00001111 per 8 bits
	movabsq	$0x0101010101010101, %r11	# multiplier

.Lloop:
	movq	(%rsi), %rax			# rax = v (one 64-bit element)

	# v = v - ((v >> 1) & 0x5555555555555555)   -> 2-bit counts
	movq	%rax, %rcx
	shrq	$1, %rcx			# logical shift: top bit handled
	andq	%r8, %rcx
	subq	%rcx, %rax

	# v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333) -> 4-bit counts
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax

	# v = (v + (v >> 4)) & 0x0f0f0f0f0f0f0f0f   -> 8-bit counts
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	# v = (v * 0x0101010101010101) >> 56	   -> byte 7 holds total count
	imulq	%r11, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx)			# counts[i] = popcount(a[i])

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop

	retq
	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
