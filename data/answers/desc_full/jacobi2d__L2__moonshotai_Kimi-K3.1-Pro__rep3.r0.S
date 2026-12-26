	.section .rodata
	.p2align 3
.LC0:
	.double 0.2

	.text
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# r8  = row stride in bytes
	# r9  = n - 1, the first excluded row/column index
	# rax = n - 4, vector-loop limit
	movq	%rsi, %r8
	salq	$3, %r8
	leaq	-1(%rsi), %r9
	leaq	-4(%rsi), %rax

	vbroadcastsd	.LC0(%rip), %ymm1

.Ltime_loop:
	# First half-step: compute B from A.
	#
	# r12 = current A row
	# r13 = current B row
	# r14 = A row above
	# r15 = A row below
	leaq	(%rdx,%r8), %r12
	leaq	(%rcx,%r8), %r13
	movq	%rdx, %r14
	leaq	(%r12,%r8), %r15
	movq	$1, %r10

.Lb_row:
	movq	$1, %r11

.Lb_vector_test:
	cmpq	%rax, %r11
	jge	.Lb_scalar_test

	vmovupd	(%r12,%r11,8), %ymm0
	vaddpd	-8(%r12,%r11,8), %ymm0, %ymm0
	vaddpd	8(%r12,%r11,8), %ymm0, %ymm0
	vaddpd	(%r15,%r11,8), %ymm0, %ymm0
	vaddpd	(%r14,%r11,8), %ymm0, %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%r11,8)

	addq	$4, %r11
	jmp	.Lb_vector_test

.Lb_scalar_test:
	cmpq	%r9, %r11
	jge	.Lb_row_done

	vmovsd	(%r12,%r11,8), %xmm0
	vaddsd	-8(%r12,%r11,8), %xmm0, %xmm0
	vaddsd	8(%r12,%r11,8), %xmm0, %xmm0
	vaddsd	(%r15,%r11,8), %xmm0, %xmm0
	vaddsd	(%r14,%r11,8), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%r11,8)

	incq	%r11
	jmp	.Lb_scalar_test

.Lb_row_done:
	addq	%r8, %r12
	addq	%r8, %r13
	addq	%r8, %r14
	addq	%r8, %r15
	incq	%r10
	cmpq	%r9, %r10
	jl	.Lb_row

	# Second half-step: compute A from B.
	#
	# r12 = current B row
	# r13 = current A row
	# r14 = B row above
	# r15 = B row below
	leaq	(%rcx,%r8), %r12
	leaq	(%rdx,%r8), %r13
	movq	%rcx, %r14
	leaq	(%r12,%r8), %r15
	movq	$1, %r10

.La_row:
	movq	$1, %r11

.La_vector_test:
	cmpq	%rax, %r11
	jge	.La_scalar_test

	vmovupd	(%r12,%r11,8), %ymm0
	vaddpd	-8(%r12,%r11,8), %ymm0, %ymm0
	vaddpd	8(%r12,%r11,8), %ymm0, %ymm0
	vaddpd	(%r15,%r11,8), %ymm0, %ymm0
	vaddpd	(%r14,%r11,8), %ymm0, %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%r11,8)

	addq	$4, %r11
	jmp	.La_vector_test

.La_scalar_test:
	cmpq	%r9, %r11
	jge	.La_row_done

	vmovsd	(%r12,%r11,8), %xmm0
	vaddsd	-8(%r12,%r11,8), %xmm0, %xmm0
	vaddsd	8(%r12,%r11,8), %xmm0, %xmm0
	vaddsd	(%r15,%r11,8), %xmm0, %xmm0
	vaddsd	(%r14,%r11,8), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%r11,8)

	incq	%r11
	jmp	.La_scalar_test

.La_row_done:
	addq	%r8, %r12
	addq	%r8, %r13
	addq	%r8, %r14
	addq	%r8, %r15
	incq	%r10
	cmpq	%r9, %r10
	jl	.La_row

	decq	%rdi
	jne	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
