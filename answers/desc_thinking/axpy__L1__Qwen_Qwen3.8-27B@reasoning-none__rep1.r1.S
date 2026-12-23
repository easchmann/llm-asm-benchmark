	.text
	.globl axpy
	.type axpy, @function
axpy:
	# System V ABI:
	#   rdi = n (long)
	#   xmm0 = a (double)
	#   rsi = x
	#   rdx = y

	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %rbp

	movq %rdi, %r12
	movq %rsi, %r13
	movq %rdx, %r14

	vbroadcastsd %xmm0, %ymm0   # ymm0 = [a, a, a, a]

	# Head: process scalar until both x and y are 32-byte aligned, or n == 0
.Lhead:
	cmpq $0, %r12
	jle .Lmain_setup
	# Check if x is aligned to 32
	movq %r13, %r8
	andq $31, %r8
	cmpq $0, %r8
	jne .Lhead_scalar
	# Check if y is aligned to 32
	movq %r14, %r8
	andq $31, %r8
	cmpq $0, %r8
	jne .Lhead_scalar
	jmp .Lmain_setup
.Lhead_scalar:
	vmovsd (%r13), %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vmovsd (%r14), %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	vmovsd %xmm2, (%r14)
	addq $8, %r13
	addq $8, %r14
	decq %r12
	jmp .Lhead

.Lmain_setup:
	# Compute tail = n % 4
	movq %r12, %r15
	andq $3, %r15
	# main_count = n - tail
	movq %r12, %rbx
	subq %r15, %rbx
	# rbx = number of AVX2 iterations (main_count / 4)
	shrq $2, %rbx

.Lmain_loop:
	testq %rbx, %rbx
	jle .Ltail
	vmovupd (%r13), %ymm1
	vmovupd (%r14), %ymm2
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd %ymm1, (%r14)
	addq $32, %r13
	addq $32, %r14
	decq %rbx
	jmp .Lmain_loop

.Ltail:
	testq %r15, %r15
	jz .Ldone

.Ltail_loop:
	vmovsd (%r13), %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vmovsd (%r14), %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	vmovsd %xmm2, (%r14)
	addq $8, %r13
	addq $8, %r14
	decq %r15
	jnz .Ltail_loop

.Ldone:
	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size axpy, .-axpy
	.section .note.GNU-stack,"",@progbits
