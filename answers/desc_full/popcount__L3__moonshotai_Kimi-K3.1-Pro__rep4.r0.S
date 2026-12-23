	.text
	.globl	popcount
	.type	popcount, @function
	.p2align	4
popcount:
	# rdi = n, rsi = a, rdx = counts
	# Count bits with a scalar SWAR reduction, requiring only baseline x86-64.
	movabs	$0x5555555555555555, %r8
	movabs	$0x3333333333333333, %r9
	movabs	$0x0f0f0f0f0f0f0f0f, %r10
	movabs	$0x0101010101010101, %r11

.Lloop:
	mov	(%rsi), %rax

	# x = x - ((x >> 1) & 0x5555...)
	mov	%rax, %rcx
	shr	$1, %rax
	and	%r8, %rax
	sub	%rax, %rcx

	# Sum adjacent two-bit fields.
	mov	%rcx, %rax
	and	%r9, %rcx
	shr	$2, %rax
	and	%r9, %rax
	add	%rcx, %rax

	# Sum adjacent four-bit fields, leaving byte-wide counts.
	mov	%rax, %rcx
	shr	$4, %rcx
	add	%rcx, %rax
	and	%r10, %rax

	# Horizontal sum of the eight byte counts.
	imul	%r11, %rax
	shr	$56, %rax
	mov	%rax, (%rdx)

	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jnz	.Lloop

	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
