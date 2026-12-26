	.text
	.globl popcount
	.type popcount, @function

popcount:
	# rdi = n, rsi = a, rdx = counts

	# Preload the masks into r8, r9, r10, r11
	movabs $0x5555555555555555, %r8
	movabs $0x3333333333333333, %r9
	movabs $0x0F0F0F0F0F0F0F0F, %r10
	movabs $0x0101010101010101, %r11

.Lloop:
	cmpq $0, %rdi
	je .Ldone

	# Load v = a[i]
	movq (%rsi), %rax

	# v = v - ((v >> 1) & 0x5555555555555555)
	movq %rax, %rcx
	shrq $1, %rcx
	andq %r8, %rcx
	subq %rcx, %rax

	# v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
	movq %rax, %rcx
	shrq $2, %rcx
	andq %r9, %rcx
	andq %r9, %rax
	addq %rcx, %rax

	# v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
	movq %rax, %rcx
	shrq $4, %rcx
	addq %rcx, %rax
	andq %r10, %rax

	# v = (v * 0x0101010101010101) >> 56
	# Use 128-bit multiplication: rdx:rax = rax * r11
	# We need to preserve rdx (counts pointer), so save it
	movq %rdx, %r12
	mulq %r11
	# rax:r12 = rax * r11, r12 has the high part (since we saved rdx to r12)
	# Actually, mulq uses rdx:rax = rax * multiplier
	# So we need to save rdx, do mulq, then rax has low 64 bits, rdx has high 64 bits
	# But we want the high 8 bits of the 128-bit result
	# Let me redo this: we need to compute (v * 0x0101010101010101) and take the top byte
	# The 128-bit result: high 64 bits are in rdx after mulq
	# We want to right shift the 128-bit result by 56, so we take bits 56-63 of the low 64 bits
	# OR we can take bits 0-7 of the high 64 bits (rdx)
	# Actually, for a 128-bit number X = X_hi * 2^64 + X_lo, X >> 56 = (X_hi << 8) | (X_lo >> 56)
	# But since we only want the top 8 bits of the final count (0-64), and the count fits in 7 bits,
	# we can just take X_lo >> 56
	movq %r12, %rdx  # restore rdx
	shrq $56, %rax

	# Store v to counts[i]
	movq %rax, (%rdx)

	# Advance pointers and decrement
	addq $8, %rsi
	addq $8, %rdx
	decq %rdi

	jmp .Lloop

.Ldone:
	ret
	.size popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
