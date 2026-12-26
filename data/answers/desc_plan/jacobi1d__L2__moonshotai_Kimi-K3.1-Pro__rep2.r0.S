	.section	.rodata
	.align 8
.LC_three:
	.double	3.0

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# RDI = tsteps, RSI = n, RDX = A, RCX = B
	# R8 = m = n - 2 (number of interior elements)
	# R9 = V = m rounded down to a multiple of 4
	movq	%rsi, %r8
	subq	$2, %r8
	movq	%r8, %r9
	andq	$-4, %r9

	vbroadcastsd	.LC_three(%rip), %ymm4

.Ltime_step:
	# First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	xorl	%eax, %eax

.Lb_vector_test:
	cmpq	%r9, %rax
	jae	.Lb_scalar_test

	vmovupd	(%rdx,%rax,8), %ymm0
	vmovupd	8(%rdx,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	16(%rdx,%rax,8), %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, 8(%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lb_vector_test

.Lb_scalar_test:
	cmpq	%r8, %rax
	jae	.La_start

	vmovsd	(%rdx,%rax,8), %xmm0
	vmovsd	8(%rdx,%rax,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	16(%rdx,%rax,8), %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rcx,%rax,8)

	incq	%rax
	jmp	.Lb_scalar_test

.La_start:
	# Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	xorl	%eax, %eax

.La_vector_test:
	cmpq	%r9, %rax
	jae	.La_scalar_test

	vmovupd	(%rcx,%rax,8), %ymm0
	vmovupd	8(%rcx,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	16(%rcx,%rax,8), %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, 8(%rdx,%rax,8)

	addq	$4, %rax
	jmp	.La_vector_test

.La_scalar_test:
	cmpq	%r8, %rax
	jae	.Lstep_done

	vmovsd	(%rcx,%rax,8), %xmm0
	vmovsd	8(%rcx,%rax,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	16(%rcx,%rax,8), %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rdx,%rax,8)

	incq	%rax
	jmp	.La_scalar_test

.Lstep_done:
	decq	%rdi
	jnz	.Ltime_step

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d
