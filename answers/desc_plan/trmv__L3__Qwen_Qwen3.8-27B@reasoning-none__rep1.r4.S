	.text
	.globl trmv
	.type trmv, @function

trmv:
	# Save callee-saved registers we will use
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11
	pushq %r8
	pushq %r9
	pushq %r10

	# Load arguments into callee-saved/temp registers
	movq %rdi, %r12   # r12 = n
	movq %rsi, %r13   # r13 = L base
	movq %rdx, %r14   # r14 = x base
	movq %rcx, %r15   # r15 = y base

	# i = 0
	movq $0, %r11

.Louter:
	cmpq %r12, %r11
	je .Ldone

	# Compute row base: &L[i* n]
	movq %r11, %rax
	imulq %r12, %rax
	shlq $3, %rax
	leaq (%r13, %rax), %r9   # r9 = pointer to L[i][0]

	# len = i + 1
	leaq 1(, %r11, 1), %rcx

	# q = len >> 2, rem = len & 3
	movq %rcx, %rdx
	shrq $2, %rdx            # rdx = q
	movq %rcx, %r10
	andq $3, %r10            # r10 = rem

	# Zero accumulator
	vxorpd %ymm0, %ymm0, %ymm0

	# Pointers for the chunk loop
	movq %r9, %rsi           # rsi = L row pointer (current)
	movq %r14, %r8           # r8  = x pointer (current)

.Lavx_loop:
	testq %rdx, %rdx
	jz .Lrem_start

	vmovupd (%rsi), %ymm1
	vmovupd (%r8), %ymm2
	vfmadd231pd %ymm2, %ymm1, %ymm0

	addq $32, %rsi
	addq $32, %r8
	decq %rdx
	jmp .Lavx_loop

.Lrem_start:
	# Accumulate remainder in xmm3
	vxorpd %xmm3, %xmm3, %xmm3
	movq $0, %rdx

.Lrem_loop:
	cmpq %r10, %rdx
	je .Lhsum_start

	vmovsd (%rsi), %xmm1
	vmovsd (%r8), %xmm2
	vmulsd %xmm1, %xmm2, %xmm4
	vaddsd %xmm4, %xmm3, %xmm3

	addq $8, %rsi
	addq $8, %r8
	incq %rdx
	jmp .Lrem_loop

.Lhsum_start:
	# Horizontal sum of ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm0, %xmm1, %xmm1
	vshufpd $1, %xmm1, %xmm1, %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	# Add remainder
	vaddsd %xmm3, %xmm2, %xmm2

	# Store y[i]
	vmovsd %xmm2, 0(%r15, %r11, 8)

	# Next row
	incq %r11
	jmp .Louter

.Ldone:
	popq %r10
	popq %r9
	popq %r8
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size trmv, .-trmv
	.section .note.GNU-stack, "", @progbits
