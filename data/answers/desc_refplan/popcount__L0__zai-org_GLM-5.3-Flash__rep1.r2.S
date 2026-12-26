# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n in rdi, a in rsi, counts in rdx.
# Computes popcount of each 64-bit element of a into counts,
# using the classic SWAR shift-and-subtract/add method.

	.text
	.globl popcount
	.type  popcount, @function
popcount:
	# Load the SWAR constant masks once.
	movabs	$0x5555555555555555, %r8		# 01 pairs mask
	movabs	$0x3333333333333333, %r9		# 02 nibble mask
	movabs	$0x0F0F0F0F0F0F0F0F, %r10		# 04 byte mask
	movabs	$0x0101010101010101, %r11		# multiplier (sum bytes)

.Lloop:
	test	%rdi, %rdi
	je	.Ldone

	mov	(%rsi), %rax			# rax = a[i]

	# v = v - ((v >> 1) & 0x5555...)   -> 2-bit field counts
	mov	%rax, %rcx
	shr	$1, %rcx
	and	%r8, %rcx
	sub	%rcx, %rax

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...) -> 4-bit field counts
	mov	%rax, %rcx
	shr	$2, %rcx
	and	%r9, %rax
	and	%r9, %rcx
	add	%rcx, %rax

	# v = (v + (v >> 4)) & 0x0F0F...  -> 8-bit field counts
	mov	%rax, %rcx
	shr	$4, %rcx
	add	%rcx, %rax
	and	%r10, %rax

	# v = (v * 0x0101...) >> 56       -> byte sums accumulated into low byte
	imul	%r11, %rax
	shr	$56, %rax

	mov	%rax, (%rdx)			# counts[i] = popcount

	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jmp	.Lloop

.Ldone:
	ret

	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
