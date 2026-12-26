	.section	.rodata
	.p2align	3
.LC_three:
	.double	3.0

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	vbroadcastsd	.LC_three(%rip), %ymm0

	movq	%rdi, %r10		# time-step countdown
	leaq	-1(%rsi), %r11		# first excluded interior index: n - 1
	leaq	-4(%rsi), %r9		# vector loop condition: i < n - 4

.Ltime_loop:
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	movq	$1, %rax

.Lb_vector_test:
	cmpq	%r9, %rax
	jge	.Lb_scalar_test

	vmovupd	-8(%rdx,%rax,8), %ymm1
	vaddpd	(%rdx,%rax,8), %ymm1, %ymm1
	vaddpd	8(%rdx,%rax,8), %ymm1, %ymm1
	vdivpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lb_vector_test

.Lb_scalar_test:
	cmpq	%r11, %rax
	jge	.La_start

	vmovsd	-8(%rdx,%rax,8), %xmm1
	vaddsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	8(%rdx,%rax,8), %xmm1, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%rax,8)

	addq	$1, %rax
	jmp	.Lb_scalar_test

.La_start:
	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	movq	$1, %rax

.La_vector_test:
	cmpq	%r9, %rax
	jge	.La_scalar_test

	vmovupd	-8(%rcx,%rax,8), %ymm1
	vaddpd	(%rcx,%rax,8), %ymm1, %ymm1
	vaddpd	8(%rcx,%rax,8), %ymm1, %ymm1
	vdivpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rax,8)

	addq	$4, %rax
	jmp	.La_vector_test

.La_scalar_test:
	cmpq	%r11, %rax
	jge	.Lnext_time_step

	vmovsd	-8(%rcx,%rax,8), %xmm1
	vaddsd	(%rcx,%rax,8), %xmm1, %xmm1
	vaddsd	8(%rcx,%rax,8), %xmm1, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)

	addq	$1, %rax
	jmp	.La_scalar_test

.Lnext_time_step:
	decq	%r10
	jnz	.Ltime_loop

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
