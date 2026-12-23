# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n in rdi, a in rsi, counts in rdx.
# Computes popcount of each 64-bit element of a into counts,
# using the classic SWAR shift-and-subtract/add method.

	.text
	.globl popcount
	.type  popcount, @function
popcount:
	# Load the SWAR constant masks once.
	movabs	r8, 0x5555555555555555		# 01 pairs mask
	movabs	r9, 0x3333333333333333		# 02 nibble mask
	movabs	r10, 0x0F0F0F0F0F0F0F0F		# 04 byte mask
	movabs	r11, 0x0101010101010101		# multiplier (sum bytes)

.Lloop:
	test	rdi, rdi
	je	.Ldone

	mov	rax, (rsi)			# rax = a[i]

	# v = v - ((v >> 1) & 0x5555...)   -> 2-bit field counts
	mov	rcx, rax
	shr	rcx, 1
	and	rcx, r8
	sub	rax, rcx

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...) -> 4-bit field counts
	mov	rcx, rax
	shr	rcx, 2
	and	rax, r9
	and	rcx, r9
	add	rax, rcx

	# v = (v + (v >> 4)) & 0x0F0F...  -> 8-bit field counts
	mov	rcx, rax
	shr	rcx, 4
	add	rax, rcx
	and	rax, r10

	# v = (v * 0x0101...) >> 56       -> byte sums accumulated into low byte
	imul	rax, r11
	shr	rax, 56

	mov	(rdx), rax			# counts[i] = popcount

	add	rsi, 8
	add	rdx, 8
	dec	rdi
	jmp	.Lloop

.Ldone:
	ret

	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
