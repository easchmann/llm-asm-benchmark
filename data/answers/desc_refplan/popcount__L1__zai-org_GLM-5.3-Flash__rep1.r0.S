# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n in rdi, a in rsi, counts in rdx.
# Computes the number of set bits of each 64-bit element of a
# and stores the result in the corresponding element of counts.

	.text
	.globl popcount
	.type  popcount, @function
popcount:
	# Load the 64-bit constants once.
	movabs	$0x5555555555555555, %r8	# pairs mask
	movabs	$0x3333333333333333, %r9	# nibbles mask
	movabs	$0x0F0F0F0F0F0F0F0F, %r10	# bytes mask
	movabs	$0x0101010101010101, %r11	# multiplier

.Lloop:
	mov	(%rsi), %rax			# v = a[i]

	# v = v - ((v >> 1) & 0x5555...)  -> 2-bit field counts
	mov	%rax, %rcx
	shr	$1, %rcx
	and	%r8, %rcx
	sub	%rcx, %rax

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)  -> 4-bit field counts
	mov	%rax, %rcx
	shr	$2, %rcx
	and	%r9, %rcx
	and	%r9, %rax
	add	%rcx, %rax

	# v = (v + (v >> 4)) & 0x0F0F...  -> 8-bit field counts
	mov	%rax, %rcx
	shr	$4, %rcx
	add	%rcx, %rax
	and	%r10, %rax

	# v = (v * 0x0101...) >> 56  -> byte 7 holds the total popcount
	imul	%r11, %rax
	shr	$56, %rax

	mov	%rax, (%rdx)			# counts[i] = popcount

	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jnz	.Lloop

	ret
	.size	popcount, .-popcount
