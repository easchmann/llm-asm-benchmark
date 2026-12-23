	.text
	.globl axpy
	.type axpy, @function
axpy:
	# rdi = n, xmm0 = a, rsi = x, rdx = y

	cmpq $0, %rdi
	je .Ldone

	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12   # n
	movq %rsi, %r13   # x
	movq %rdx, %r14   # y

	# Compute number of 256-bit chunks
	movq %r12, %r15
	shr $2, %r15      # r15 = n/4

	# Splat a into 256-bit
	vbroadcastsd %xmm0, %ymm2

	# Vector loop
	movq $0, %rax
.Lvec_loop:
	cmpq %r15, %rax
	je .Lvec_end

	vmovupd (%r13), %ymm0
	vmulpd %ymm2, %ymm0, %ymm0
	vmovupd (%r14), %ymm1
	vaddpd %ymm0, %ymm1, %ymm0
	vmovupd %ymm0, (%r14)

	addq $32, %r13
	addq $32, %r14
	addq $1, %rax
	jmp .Lvec_loop

.Lvec_end:
	# Remainder: n % 4 elements
	movq %r12, %rbx
	andq $3, %rbx

	cmpq $0, %rbx
	je .Ldone

.Lscalar_loop:
	cmpq $0, %rbx
	je .Ldone

	# Load a into xmm1
	movsd %xmm0, %xmm1

	# Load x[i]
	vmovsd (%r13), %xmm0
	# a * x[i]
	vmulsd %xmm1, %xmm0, %xmm0
	# Load y[i]
	vmovsd (%r14), %xmm1
	# y[i] + a*x[i]
	vaddsd %xmm0, %xmm1, %xmm0
	# Store
	vmovsd %xmm0, (%r14)

	addq $8, %r13
	addq $8, %r14
	subq $1, %rbx
	jmp .Lscalar_loop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size axpy, .-axpy
