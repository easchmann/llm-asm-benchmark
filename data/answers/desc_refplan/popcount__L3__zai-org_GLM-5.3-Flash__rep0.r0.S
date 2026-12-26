# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n in rdi, a in rsi, counts in rdx.
# Counts the number of set bits of each 64-bit element of a
# using the shift-and-add (SWAR) method, storing one result per element.
# No vector extension is required: POPCNT is not part of SSE2/AVX/AVX2,
# so the counting is done with the classic shift/mask sequence.

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# rcx is the value/accumulator, r8-r11 hold constants.
	movabsq	$0x5555555555555555, %r8	# pairs mask
	movabsq	$0x3333333333333333, %r9	# nibbles mask
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10	# bytes mask
	movabsq	$0x0101010101010101, %r11	# sum multiplier

.Lloop:
	movq	(%rsi), %rcx			# rcx = a[i]

	# 2-bit counts: v -= (v >> 1) & 0x5555...
	movq	%rcx, %rax
	shrq	$1, %rax
	andq	%r8, %rax
	subq	%rax, %rcx

	# 4-bit counts: (v & 0x3333...) + ((v >> 2) & 0x3333...)
	movq	%rcx, %rax
	shrq	$2, %rax
	andq	%r9, %rax
	andq	%r9, %rcx
	addq	%rax, %rcx

	# 8-bit counts: (v + (v >> 4)) & 0x0F0F...
	movq	%rcx, %rax
	shrq	$4, %rax
	addq	%rax, %rcx
	andq	%r10, %rcx

	# 16-bit totals: v * 0x0101... ; each 8-bit byte field of the
	# low 64 bits then holds the sum of bytes up to that field.
	# imul keeps the low 64 bits, which is exactly what we need.
	imulq	%r11, %rcx

	# Total is in the top byte: (v >> 56) & 0xFF, logical shift.
	shrq	$56, %rcx

	movq	%rcx, (%rdx)			# counts[i] = popcount

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop

	ret
	.size	popcount, .-popcount
