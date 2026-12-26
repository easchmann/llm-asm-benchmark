# void popcount(long n, const unsigned long *a, long *counts)
# Counts the number of set bits in each 64-bit element of a and stores
# the result in the corresponding element of counts.
# Uses the classic shift-and-mask method (no POPCNT, no vectors).

	.text
	.globl popcount
	.type  popcount, @function
popcount:
	# rdi = n, rsi = a, rdx = counts

	movabsq	$0x5555555555555555, %r8	# mask for 2-bit fields
	movabsq	$0x3333333333333333, %r9	# mask for 4-bit fields
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10	# mask for 8-bit fields
	movabsq	$0x0101010101010101, %r11	# multiplier

.Lloop:
	testq	%rdi, %rdi
	je	.Ldone

	movq	(%rsi), %rax		# v = a[i]

	# v = v - ((v >> 1) & 0x5555...)
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax

	# v = (v + (v >> 4)) & 0x0F0F...
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	# v = (v * 0x0101...) >> 56 : top byte holds the total popcount
	imulq	%r11, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx)		# counts[i] = popcount(a[i])

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jmp	.Lloop

.Ldone:
	xorl	%eax, %eax
	ret
	.size	popcount, .-popcount
