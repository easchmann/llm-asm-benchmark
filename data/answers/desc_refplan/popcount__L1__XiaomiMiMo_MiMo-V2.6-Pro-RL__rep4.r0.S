	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# rdi = n (elements remaining), rsi = a, rdx = counts
	# Load the SWAR masks / multiplier once.
	movabs	$0x5555555555555555, %r8
	movabs	$0x3333333333333333, %r9
	movabs	$0x0F0F0F0F0F0F0F0F, %r10
	movabs	$0x0101010101010101, %r11

.Lloop:
	movq	(%rsi), %rax		# v = a[i]

	# 2-bit counts: v = v - ((v >> 1) & 0x55...)
	movq	%rax, %rcx
	shrq	$1, %rcx		# logical shift: top bit must be counted
	andq	%r8, %rcx
	subq	%rcx, %rax

	# 4-bit counts: v = (v & 0x33...) + ((v >> 2) & 0x33...)
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax

	# 8-bit counts: v = (v + (v >> 4)) & 0x0F...
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	# Sum the byte counts: total = (v * 0x01...) >> 56
	# Use imul (two-operand form) so rdx (counts pointer) is preserved.
	imulq	%r11, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx)		# counts[i] = total
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop

	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
