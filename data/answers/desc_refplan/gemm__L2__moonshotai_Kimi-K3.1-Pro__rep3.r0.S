	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx

	/* rbx = nj rounded down to a multiple of four. */
	movq	%rsi, %rbx
	andq	$-4, %rbx

	/* Keep a four-lane copy of beta for row scaling. */
	vbroadcastsd	%xmm1, %ymm5

.Lrow_loop:
	/* Scale the current C row by beta. */
	xorl	%eax, %eax

.Lscale_vector_loop:
	cmpq	%rbx, %rax
	jge	.Lscale_scalar_loop
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm5, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vector_loop

.Lscale_scalar_loop:
	cmpq	%rsi, %rax
	jge	.Linit_k
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm3, %xmm1, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_scalar_loop

.Linit_k:
	xorl	%r11d, %r11d
	movq	%r9, %r10

.Lk_loop:
	cmpq	%rdx, %r11
	jge	.Lnext_row

	/* xmm2 = alpha * A[i][k], then broadcast it to ymm2. */
	vmulsd	(%r8,%r11,8), %xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax

.Laccumulate_vector_loop:
	cmpq	%rbx, %rax
	jge	.Laccumulate_scalar_loop
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Laccumulate_vector_loop

.Laccumulate_scalar_loop:
	cmpq	%rsi, %rax
	jge	.Lnext_k
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm3
	vmovsd	(%rcx,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)
	incq	%rax
	jmp	.Laccumulate_scalar_loop

.Lnext_k:
	leaq	(%r10,%rsi,8), %r10
	incq	%r11
	jmp	.Lk_loop

.Lnext_row:
	leaq	(%rcx,%rsi,8), %rcx
	leaq	(%r8,%rdx,8), %r8
	decq	%rdi
	jne	.Lrow_loop

	vzeroupper
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
