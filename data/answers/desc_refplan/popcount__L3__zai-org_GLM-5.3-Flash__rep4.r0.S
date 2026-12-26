# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n in rdi, a in rsi, counts in rdx.
# SWAR bit-count in general-purpose registers (POPCNT is not part of
# SSE2/AVX/AVX2, so the shift-and-mask method is used).

	.text
	.globl popcount
popcount:
	movabsq	$0x5555555555555555, %r8	# pairs mask
	movabsq	$0x3333333333333333, %r9	# nibbles mask
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10	# bytes mask
	movabsq	$0x0101010101010101, %r11	# multiplier

.Lloop:
	movq	(%rsi), %rax		# v = a[i]
	movq	%rax, %rcx
	shrq	$1, %rcx		# v >> 1 (logical)
	andq	%r8, %rcx		# (v >> 1) & 0x5555...
	subq	%rcx, %rax		# v = v - ((v>>1)&m1) : 2-bit counts

	movq	%rax, %rcx
	shrq	$2, %rcx		# v >> 2 (logical)
	andq	%r9, %rax		# v & 0x3333...
	andq	%r9, %rcx		# (v >> 2) & 0x3333...
	addq	%rcx, %rax		# 4-bit counts

	movq	%rax, %rcx
	shrq	$4, %rcx		# v >> 4 (logical)
	addq	%rcx, %rax		# v + (v >> 4)
	andq	%r10, %rax		# byte counts (each < 256)

	imulq	%r11, %rax		# v * 0x0101... : sum of bytes in top byte
	shrq	$56, %rax		# total popcount in low byte (logical)

	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop

	ret
	.size	popcount, .-popcount
	.type	popcount, @function
