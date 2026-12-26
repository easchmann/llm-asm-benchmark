	.globl popcount
	.type popcount, @function

popcount:
	# rdi = n, rsi = a, rdx = counts
	# Load constants into registers
	movl $0x55555555, %eax
	movl $0x55555555, %edx
	movq %rdx, %r8
	shlq $32, %r8
	movl $0x55555555, %eax
	movq %rax, %r8
	shrq $32, %rax
	movq %rax, %r8
	# Actually, let me just use movabs
	movabs $0x5555555555555555, %r8
	movabs $0x3333333333333333, %r9
	movabs $0x0f0f0f0f0f0f0f0f, %r10
	movabs $0x0101010101010101, %r11

.Lloop:
	cmpq $0, %rdi
	je .Ldone

	movq (%rsi), %rax

	# v = v - ((v >> 1) & 0x5555...)
	movq %rax, %rcx
	shrq $1, %rcx
	andq %r8, %rcx
	subq %rcx, %rax

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
	movq %rax, %rcx
	shrq $2, %rcx
	andq %r9, %rcx
	andq %r9, %rax
	addq %rcx, %rax

	# v = (v + (v >> 4)) & 0x0F0F...
	movq %rax, %rcx
	shrq $4, %rcx
	addq %rcx, %rax
	andq %r10, %rax

	# v = (v * 0x0101...) >> 56
	imulq %r11, %rax
	shrq $56, %rax

	movq %rax, (%rdx)

	addq $8, %rsi
	addq $8, %rdx
	decq %rdi
	jmp .Lloop

.Ldone:
	ret
	.size popcount, .-popcount
