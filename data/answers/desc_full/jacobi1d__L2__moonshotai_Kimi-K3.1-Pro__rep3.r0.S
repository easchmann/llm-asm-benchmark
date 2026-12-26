	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	#
	# r9 = n - 1: first index outside the interior.
	# r8 = ((n - 2) & ~3) + 1: first index after the vectorized part.
	movq	%rsi, %r9
	decq	%r9
	leaq	-2(%rsi), %r8
	andq	$-4, %r8
	incq	%r8

	vbroadcastsd	.LCthree(%rip), %ymm3

.Ltime_step:
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	movl	$1, %eax
.Lb_vector_loop:
	cmpq	%r8, %rax
	jge	.Lb_scalar_loop

	vmovupd	-8(%rdx,%rax,8), %ymm0
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lb_vector_loop

.Lb_scalar_loop:
	cmpq	%r9, %rax
	jge	.Lprepare_a

	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lb_scalar_loop

.Lprepare_a:
	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	movl	$1, %eax
.La_vector_loop:
	cmpq	%r8, %rax
	jge	.La_scalar_loop

	vmovupd	-8(%rcx,%rax,8), %ymm0
	vaddpd	(%rcx,%rax,8), %ymm0, %ymm0
	vaddpd	8(%rcx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rax,8)

	addq	$4, %rax
	jmp	.La_vector_loop

.La_scalar_loop:
	cmpq	%r9, %rax
	jge	.Lstep_done

	vmovsd	-8(%rcx,%rax,8), %xmm0
	vaddsd	(%rcx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rcx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax,8)

	incq	%rax
	jmp	.La_scalar_loop

.Lstep_done:
	decq	%rdi
	jne	.Ltime_step

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.p2align	3
.LCthree:
	.double	3.0

	.section	.note.GNU-stack,"",@progbits
