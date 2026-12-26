	.text
	.globl popcount
	.type popcount, @function

popcount:
	# rdi = n, rsi = a, rdx = counts
	# Save callee-saved registers we will clobber
	pushq %r12
	pushq %rbx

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
	# mulq clobbers rdx, so save rdx in r12
	movq %rdx, %r12
	mulq %r11
	# After mulq %r11: rdx:rax = rax * r11
	# The high 64 bits are in rdx, low 64 bits in rax
	# We want bits 56-63 of the low 64 bits (which is the count)
	# Since the max count is 64 (0x40), it fits in 7 bits
	# rax >> 56 gives us the top byte of the low 64-bit product
	movq %r12, %rdx
	shrq $56, %rax

	# Store v to counts[i]
	movq %rax, (%rdx)

	# Advance pointers and decrement
	addq $8, %rsi
	addq $8, %rdx
	decq %rdi

	jmp .Lloop

.Ldone:
	# Restore callee-saved registers
	popq %rbx
	popq %r12
	ret

	.size popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
