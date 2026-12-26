	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx

	# rbx = number of columns handled by the four-wide vector loops.
	movq	%rsi, %rbx
	andq	$-4, %rbx

	# Keep scalar alpha and beta in xmm0 and xmm1; ymm5 holds beta.
	vbroadcastsd	%xmm1, %ymm5

.Lrow_loop:
	# Scale the current row of C by beta, four columns at a time.
	xorl	%eax, %eax
	testq	%rbx, %rbx
	je	.Lscale_scalar_start

.Lscale_vector_loop:
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lscale_vector_loop

.Lscale_scalar_start:
	movq	%rbx, %rax
	cmpq	%rsi, %rax
	jae	.Linit_k

.Lscale_scalar_loop:
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lscale_scalar_loop

.Linit_k:
	xorl	%r11d, %r11d
	movq	%r9, %r10

.Lk_loop:
	# xmm2/ymm2 = alpha * A[i][k].
	vmulsd	(%r8,%r11,8), %xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax
	testq	%rbx, %rbx
	je	.Lproduct_scalar_start

.Lproduct_vector_loop:
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lproduct_vector_loop

.Lproduct_scalar_start:
	movq	%rbx, %rax
	cmpq	%rsi, %rax
	jae	.Lnext_k

.Lproduct_scalar_loop:
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rcx,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lproduct_scalar_loop

.Lnext_k:
	leaq	(%r10,%rsi,8), %r10
	incq	%r11
	cmpq	%rdx, %r11
	jb	.Lk_loop

	# Advance to the next rows of C and A.
	leaq	(%rcx,%rsi,8), %rcx
	leaq	(%r8,%rdx,8), %r8
	decq	%rdi
	jne	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
