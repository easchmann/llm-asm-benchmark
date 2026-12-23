	.section .rodata
	.p2align 3
.LC0:
	.double 0.2

	.text
	.globl jacobi2d
	.type jacobi2d, @function
	.p2align 4
jacobi2d:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# R12 = source, R13 = destination (initially A and B).
	movq %rdx, %r12
	movq %rcx, %r13

	# R14 = row stride in bytes, RDX = negative row stride.
	movq %rsi, %r14
	salq $3, %r14
	movq %r14, %rdx
	negq %rdx

	# RBP = n - 2 interior rows/columns, R15 = time steps remaining.
	leaq -2(%rsi), %rbp
	movq %rdi, %r15

	vbroadcastsd .LC0(%rip), %ymm0

.Ltime_step:
	movl $2, %ebx

.Lpass:
	movq %rbp, %rax
	leaq (%r12,%r14), %r8       # Source row 1, column 0.
	leaq (%r13,%r14), %r9       # Destination row 1, column 0.

.Lrow_loop:
	leaq 8(%r8), %r10           # Current source element (i,1).
	leaq 8(%r9), %r11           # Current destination element (i,1).
	movq %rbp, %rcx             # Interior columns remaining.

.Lvector_test:
	cmpq $4, %rcx
	jb .Ltail_test

	# Center, left, right, row i+1, then row i-1.
	vmovupd (%r10), %ymm1
	vmovupd -8(%r10), %ymm2
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd 8(%r10), %ymm2
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd (%r10,%r14), %ymm2
	vaddpd %ymm2, %ymm1, %ymm1
	vmovupd (%r10,%rdx), %ymm2
	vaddpd %ymm2, %ymm1, %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%r11)

	addq $32, %r10
	addq $32, %r11
	subq $4, %rcx
	jmp .Lvector_test

.Ltail_test:
	testq %rcx, %rcx
	je .Lrow_done

.Lscalar_loop:
	vmovsd (%r10), %xmm1
	vmovsd -8(%r10), %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	vmovsd 8(%r10), %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	vmovsd (%r10,%r14), %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	vmovsd (%r10,%rdx), %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vmovsd %xmm1, (%r11)

	addq $8, %r10
	addq $8, %r11
	decq %rcx
	jne .Lscalar_loop

.Lrow_done:
	addq %r14, %r8
	addq %r14, %r9
	decq %rax
	jne .Lrow_loop

	# Swap source and destination after each pass.
	movq %r12, %rsi
	movq %r13, %r12
	movq %rsi, %r13

	decq %rbx
	jne .Lpass

	decq %r15
	jne .Ltime_step

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size jacobi2d, .-jacobi2d
	.section .note.GNU-stack,"",@progbits
