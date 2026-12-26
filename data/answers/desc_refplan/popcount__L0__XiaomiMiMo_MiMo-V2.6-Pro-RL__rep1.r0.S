	.file	"popcount.S"
	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# System V: n in rdi, a in rsi, counts in rdx
	# rdi = remaining element count, rsi/rdx advance by 8 bytes per element
	# rax = current value / result, rcx = temporary
	# r8,r9,r10 = SWAR masks, r11 = 0x0101010101010101 multiplier

	movabs	$0x5555555555555555, %r8
	movabs	$0x3333333333333333, %r9
	movabs	$0x0F0F0F0F0F0F0F0F, %r10
	movabs	$0x0101010101010101, %r11

.Lloop:
	movq	(%rsi), %rax		# v = a[i]

	# v = v - ((v >> 1) & 0x5555...)        -> 2-bit counters
	movq	%rax, %rcx
	shr	$1, %rcx
	and	%r8, %rcx
	sub	%rcx, %rax

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)   -> 4-bit counters
	movq	%rax, %rcx
	shr	$2, %rcx
	and	%r9, %rcx
	and	%r9, %rax
	add	%rcx, %rax

	# v = (v + (v >> 4)) & 0x0F0F...         -> 8-bit counters
	movq	%rax, %rcx
	shr	$4, %rcx
	add	%rcx, %rax
	and	%r10, %rax

	# v = (v * 0x0101...) >> 56              -> total in top byte
	imul	%r11, %rax
	shr	$56, %rax

	movq	%rax, (%rdx)		# counts[i] = c
	addq	$8, %rsi
	addq	$8, %rdx
	dec	%rdi
	jnz	.Lloop

	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
