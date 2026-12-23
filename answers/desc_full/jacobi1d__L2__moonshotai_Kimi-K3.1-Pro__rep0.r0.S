	.section	.rodata
	.p2align	3
.LC_three:
	.double	3.0

	.text
	.p2align	4
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# ymm3/xmm3 contains the divisor 3.0.
	vbroadcastsd	.LC_three(%rip), %ymm3

	# A vector iteration at index i handles i through i+3 and is valid
	# while i < n-4.  Scalar iterations continue while i < n-1.
	leaq	-4(%rsi), %r8
	leaq	-1(%rsi), %r9

.Ltime_loop:
	# First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
	movl	$1, %eax

.LB_vector_loop:
	cmpq	%r8, %rax
	jge	.LB_scalar_loop
	vmovupd	-8(%rdx,%rax,8), %ymm0
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.LB_vector_loop

.LB_scalar_loop:
	cmpq	%r9, %rax
	jge	.Lstart_A_pass
	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.LB_scalar_loop

.Lstart_A_pass:
	# Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
	movl	$1, %eax

.LA_vector_loop:
	cmpq	%r8, %rax
	jge	.LA_scalar_loop
	vmovupd	-8(%rcx,%rax,8), %ymm0
	vaddpd	(%rcx,%rax,8), %ymm0, %ymm0
	vaddpd	8(%rcx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rax,8)
	addq	$4, %rax
	jmp	.LA_vector_loop

.LA_scalar_loop:
	cmpq	%r9, %rax
	jge	.Lstep_done
	vmovsd	-8(%rcx,%rax,8), %xmm0
	vaddsd	(%rcx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rcx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax,8)
	incq	%rax
	jmp	.LA_scalar_loop

.Lstep_done:
	decq	%rdi
	jnz	.Ltime_loop

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
