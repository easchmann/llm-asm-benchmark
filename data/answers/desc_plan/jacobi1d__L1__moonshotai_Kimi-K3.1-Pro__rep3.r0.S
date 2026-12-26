	.section .rodata
	.p2align 3
.Lthree:
	.double 3.0

	.text
	.globl jacobi1d
	.type jacobi1d, @function
jacobi1d:
	# m = n - 2
	# R8 = E = 8*m, the ending byte offset for each sweep.
	# R9 = V = 32*floor(m/4), the end of the vector portion.
	leaq	-2(%rsi), %rsi
	movq	%rsi, %r8
	shlq	$3, %r8
	movq	%rsi, %r9
	shrq	$2, %r9
	shlq	$5, %r9

	vbroadcastsd	.Lthree(%rip), %ymm3

.Ltime_loop:
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	xorl	%eax, %eax

.LB_vector_loop:
	cmpq	%r9, %rax
	jae	.LB_scalar_loop

	vmovupd	(%rdx,%rax), %ymm0
	vmovupd	8(%rdx,%rax), %ymm1
	vmovupd	16(%rdx,%rax), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, 8(%rcx,%rax)

	addq	$32, %rax
	jmp	.LB_vector_loop

.LB_scalar_loop:
	cmpq	%r8, %rax
	jae	.LA_start

	vmovsd	(%rdx,%rax), %xmm0
	vaddsd	8(%rdx,%rax), %xmm0, %xmm0
	vaddsd	16(%rdx,%rax), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rcx,%rax)

	addq	$8, %rax
	jmp	.LB_scalar_loop

.LA_start:
	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	xorl	%eax, %eax

.LA_vector_loop:
	cmpq	%r9, %rax
	jae	.LA_scalar_loop

	vmovupd	(%rcx,%rax), %ymm0
	vmovupd	8(%rcx,%rax), %ymm1
	vmovupd	16(%rcx,%rax), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, 8(%rdx,%rax)

	addq	$32, %rax
	jmp	.LA_vector_loop

.LA_scalar_loop:
	cmpq	%r8, %rax
	jae	.Ltime_step_done

	vmovsd	(%rcx,%rax), %xmm0
	vaddsd	8(%rcx,%rax), %xmm0, %xmm0
	vaddsd	16(%rcx,%rax), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rdx,%rax)

	addq	$8, %rax
	jmp	.LA_scalar_loop

.Ltime_step_done:
	decq	%rdi
	jne	.Ltime_loop

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section .note.GNU-stack,"",@progbits
