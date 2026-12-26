	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# rdi = n (remaining count), rsi = a, rdx = counts
	# Load the constant masks once; they survive the whole loop.
	movabs	$0x5555555555555555, %r8
	movabs	$0x3333333333333333, %r9
	movabs	$0x0F0F0F0F0F0F0F0F, %r10
	movabs	$0x0101010101010101, %r11
	.p2align	4
.Lloop:
	mov	(%rsi), %rax		# v = a[i]

	# v = v - ((v >> 1) & 0x5555...)	(2-bit counts)
	mov	%rax, %rcx
	shr	$1, %rcx
	and	%r8, %rcx
	sub	%rcx, %rax

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)	(4-bit counts)
	mov	%rax, %rcx
	shr	$2, %rcx
	and	%r9, %rax
	and	%r9, %rcx
	add	%rcx, %rax

	# v = (v + (v >> 4)) & 0x0F0F...	(8-bit counts)
	mov	%rax, %rcx
	shr	$4, %rcx
	add	%rcx, %rax
	and	%r10, %rax

	# v = (v * 0x0101...) >> 56	(sum bytes into top byte)
	imul	%r11, %rax
	shr	$56, %rax

	mov	%rax, (%rdx)		# counts[i] = v
	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jne	.Lloop
	ret
	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
