	.file	"popcount.S"
	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# rdi = n (count of remaining elements), rsi = a, rdx = counts
	# Semantic: counts[i] = popcount(a[i]) for i in [0, n)
	movabsq	$0x5555555555555555, %r8	# mask: 2-bit groups
	movabsq	$0x3333333333333333, %r9	# mask: 4-bit groups
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10	# mask: 8-bit groups
	movabsq	$0x0101010101010101, %r11	# horizontal-add multiplier

	.p2align 4
.Lloop:
	movq	(%rsi), %rax			# v = a[i]

	# bits = v - ((v >> 1) & 0x55..55)   -> 2-bit partial counts
	movq	%rax, %rcx
	shrq	$1, %rcx			# logical shift (unsigned)
	andq	%r8, %rcx
	subq	%rcx, %rax

	# bits = (bits & 0x33..33) + ((bits >> 2) & 0x33..33)  -> 4-bit counts
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax

	# bits = (bits + (bits >> 4)) & 0x0f..0f  -> 8-bit counts
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	# bits = (bits * 0x01..01) >> 56  -> total count in low byte
	imulq	%r11, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx)			# counts[i] = bits
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop

	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
