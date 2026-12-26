	.text
	.globl	popcount
	.type	popcount, @function

popcount:
	movabsq	$0x5555555555555555, %r8		# mask 0101..01
	movabsq	$0x3333333333333333, %r9		# mask 0011..11
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10	# mask 0000 1111 (per byte)
	movabsq	$0x0101010101010101, %r11	# multiplier

	# rdi = remaining elements, rsi = a cursor, rdx = counts cursor
	subq	%rdi, %rdi			# not used; n >= 1 guaranteed
	# (loop is entered unconditionally-safe, see test below)

	testq	%rdi, %rdi
	jle	.Ldone				# n >= 1 by contract, but harmless

	.p2align 4
.Lloop:
	# v = a[i]
	movq	(%rsi), %rax

	# v = v - ((v >> 1) & 0x5555...)     -> 2-bit counters
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)   -> 4-bit counters
	movq	%rax, %rcx
	andq	%r9, %rax
	shrq	$2, %rcx
	andq	%r9, %rcx
	addq	%rcx, %rax

	# v = (v + (v >> 4)) & 0x0F0F...     -> 8-bit counters
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	# v = (v * 0x0101...) >> 56          -> total in top byte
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
