	.text
	.globl	popcount
	.type	popcount, @function

popcount:
	# System V: rdi = n, rsi = a, rdx = counts (all caller-saved)
	movabsq	$0x5555555555555555, %r8		# 0b0101...0101 : 2-bit mask
	movabsq	$0x3333333333333333, %r9		# 0b0011...0011 : 4-bit mask
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10	# 0x0F..0F      : byte mask
	movabsq	$0x0101010101010101, %r11	# multiplier

	testq	%rdi, %rdi			# n >= 1 by contract, but be safe
	jle	.Ldone

	.p2align 4
.Lloop:
	# rax = v = a[i]
	movq	(%rsi), %rax

	# v = v - ((v >> 1) & 0x5555...)   -> 2-bit partial counts
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)  -> 4-bit counts
	movq	%rax, %rcx
	andq	%r9, %rax
	shrq	$2, %rcx
	andq	%r9, %rcx
	addq	%rcx, %rax

	# v = (v + (v >> 4)) & 0x0F0F...    -> byte counts (each byte <= 8)
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	# v = (v * 0x0101...) >> 56         -> total popcount in top byte
	imulq	%r11, %rax
	shrq	$56, %rax

	# counts[i] = v
	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop

.Ldone:
	ret

	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
