	.section	.rodata
	.p2align	3
.LC_0_2:
	.double	0.2

	.text
	.p2align	4
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13

	# r8 = row stride in bytes.
	movq	%rsi, %r8
	shlq	$3, %r8

	# r12 = first column not handled by the four-wide vector loop.
	# There are n-2 interior columns, hence floor((n-2)/4) vectors.
	leaq	-2(%rsi), %r12
	shrq	$2, %r12
	shlq	$2, %r12
	incq	%r12

	# r13 = n-1, one past the last interior column.
	leaq	-1(%rsi), %r13

	vbroadcastsd	.LC_0_2(%rip), %ymm1

.Ltime_loop:
	# First half-step: B = stencil(A).
	leaq	-2(%rsi), %r9		# number of interior rows
	movq	%rdx, %r10		# source row i-1
	leaq	(%rdx,%r8), %r11	# source row i
	leaq	(%r11,%r8), %rax	# source row i+1
	leaq	(%rcx,%r8), %rbx	# destination row i

.Lb_row_loop:
	movl	$1, %ebp		# j = 1
	cmpq	%r12, %rbp
	je	.Lb_scalar_test

	.p2align	4
.Lb_vector_loop:
	vmovupd	(%r11,%rbp,8), %ymm0
	vaddpd	-8(%r11,%rbp,8), %ymm0, %ymm0
	vaddpd	8(%r11,%rbp,8), %ymm0, %ymm0
	vaddpd	(%r10,%rbp,8), %ymm0, %ymm0
	vaddpd	(%rax,%rbp,8), %ymm0, %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx,%rbp,8)

	addq	$4, %rbp
	cmpq	%r12, %rbp
	jne	.Lb_vector_loop

.Lb_scalar_test:
	cmpq	%r13, %rbp
	je	.Lb_next_row

.Lb_scalar_loop:
	vmovsd	(%r11,%rbp,8), %xmm0
	vaddsd	-8(%r11,%rbp,8), %xmm0, %xmm0
	vaddsd	8(%r11,%rbp,8), %xmm0, %xmm0
	vaddsd	(%r10,%rbp,8), %xmm0, %xmm0
	vaddsd	(%rax,%rbp,8), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx,%rbp,8)

	incq	%rbp
	cmpq	%r13, %rbp
	jne	.Lb_scalar_loop

.Lb_next_row:
	addq	%r8, %r10
	addq	%r8, %r11
	addq	%r8, %rax
	addq	%r8, %rbx
	decq	%r9
	jne	.Lb_row_loop

	# Second half-step: A = stencil(B).
	leaq	-2(%rsi), %r9
	movq	%rcx, %r10
	leaq	(%rcx,%r8), %r11
	leaq	(%r11,%r8), %rax
	leaq	(%rdx,%r8), %rbx

.La_row_loop:
	movl	$1, %ebp
	cmpq	%r12, %rbp
	je	.La_scalar_test

	.p2align	4
.La_vector_loop:
	vmovupd	(%r11,%rbp,8), %ymm0
	vaddpd	-8(%r11,%rbp,8), %ymm0, %ymm0
	vaddpd	8(%r11,%rbp,8), %ymm0, %ymm0
	vaddpd	(%r10,%rbp,8), %ymm0, %ymm0
	vaddpd	(%rax,%rbp,8), %ymm0, %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx,%rbp,8)

	addq	$4, %rbp
	cmpq	%r12, %rbp
	jne	.La_vector_loop

.La_scalar_test:
	cmpq	%r13, %rbp
	je	.La_next_row

.La_scalar_loop:
	vmovsd	(%r11,%rbp,8), %xmm0
	vaddsd	-8(%r11,%rbp,8), %xmm0, %xmm0
	vaddsd	8(%r11,%rbp,8), %xmm0, %xmm0
	vaddsd	(%r10,%rbp,8), %xmm0, %xmm0
	vaddsd	(%rax,%rbp,8), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx,%rbp,8)

	incq	%rbp
	cmpq	%r13, %rbp
	jne	.La_scalar_loop

.La_next_row:
	addq	%r8, %r10
	addq	%r8, %r11
	addq	%r8, %rax
	addq	%r8, %rbx
	decq	%r9
	jne	.La_row_loop

	decq	%rdi
	jne	.Ltime_loop

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.note.GNU-stack,"",@progbits
