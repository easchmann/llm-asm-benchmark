	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# R9 = IEND = 8 * (n - 1)
	movq	%rsi, %r9
	decq	%r9
	shlq	$3, %r9

	# R8 = VEND = 8 * (1 + ((n - 2) & -4))
	leaq	-2(%rsi), %r8
	andq	$-4, %r8
	incq	%r8
	shlq	$3, %r8

	# YMM2 contains four copies of 3.0; XMM2 supplies the scalar constant.
	vbroadcastsd	.LC3(%rip), %ymm2

.Ltime_loop:
	# First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
	movq	$8, %rax

.Lb_vector_loop:
	cmpq	%r8, %rax
	jae	.Lb_scalar_loop
	vmovupd	-8(%rdx,%rax), %ymm0
	vmovupd	(%rdx,%rax), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rdx,%rax), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax)
	addq	$32, %rax
	jmp	.Lb_vector_loop

.Lb_scalar_loop:
	cmpq	%r9, %rax
	jae	.La_sweep_start
	vmovsd	-8(%rdx,%rax), %xmm0
	vaddsd	(%rdx,%rax), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax), %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	jmp	.Lb_scalar_loop

.La_sweep_start:
	# Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
	movq	$8, %rax

.La_vector_loop:
	cmpq	%r8, %rax
	jae	.La_scalar_loop
	vmovupd	-8(%rcx,%rax), %ymm0
	vmovupd	(%rcx,%rax), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rcx,%rax), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rax)
	addq	$32, %rax
	jmp	.La_vector_loop

.La_scalar_loop:
	cmpq	%r9, %rax
	jae	.Lstep_done
	vmovsd	-8(%rcx,%rax), %xmm0
	vaddsd	(%rcx,%rax), %xmm0, %xmm0
	vaddsd	8(%rcx,%rax), %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax)
	addq	$8, %rax
	jmp	.La_scalar_loop

.Lstep_done:
	decq	%rdi
	jnz	.Ltime_loop

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align 8
.LC3:
	.double	3.0

	.section	.note.GNU-stack,"",@progbits
