	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# rdi = n, rsi = a, rdx = counts
	movabsq	$0x5555555555555555, %r8	# mask: 0b01010101...
	movabsq	$0x3333333333333333, %r9	# mask: 0b00110011...
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10	# mask: 0b00001111...
	movabsq	$0x0101010101010101, %r11	# multiplier: sum bytes into top byte
.Lloop:
	movq	(%rsi), %rax		# v = a[i]

	# v = v - ((v >> 1) & 0x5555...)
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax		# 2-bit partial counts

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
	movq	%rax, %rcx
	andq	%r9, %rax
	shrq	$2, %rcx
	andq	%r9, %rcx
	addq	%rcx, %rax		# 4-bit partial counts

	# v = (v + (v >> 4)) & 0x0F0F...
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax		# 8-bit partial counts

	# v = (v * 0x0101...) >> 56; top byte of low 64-bit product is the total
	imulq	%r11, %rax		# low 64 bits; sign of multiply is irrelevant here
	shrq	$56, %rax		# logical shift: result is 0..64

	movq	%rax, (%rdx)		# counts[i] = v
	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rdi
	jne	.Lloop
	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
