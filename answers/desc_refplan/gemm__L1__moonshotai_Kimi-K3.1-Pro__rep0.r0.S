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
	/* Scale the current row of C by beta. */
	xorl	%eax, %eax

.Lscale_vector_loop:
	cmpq	%rbx, %rax
	jae	.Lscale_scalar_loop
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vector_loop

.Lscale_scalar_loop:
	cmpq	%rsi, %rax
	jae	.Lscale_done
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_scalar_loop

.Lscale_done:
	/* Restart B at row zero for this row of C. */
	movq	%r9, %r10
	xorl	%r11d, %r11d

.Lk_loop:
	cmpq	%rdx, %r11
	jae	.Lrow_done

	/* s = alpha * A[i][k], broadcast to all four lanes. */
	vmovsd	(%r8,%r11,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax

.Lupdate_vector_loop:
	cmpq	%rbx, %rax
	jae	.Lupdate_scalar_loop
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lupdate_vector_loop

.Lupdate_scalar_loop:
	cmpq	%rsi, %rax
	jae	.Lk_done
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rcx,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lupdate_scalar_loop

.Lk_done:
	/* Advance to the next row of B and next k. */
	leaq	(%r10,%rsi,8), %r10
	incq	%r11
	jmp	.Lk_loop

.Lrow_done:
	/* Advance to the next rows of C and A. */
	leaq	(%rcx,%rsi,8), %rcx
	leaq	(%r8,%rdx,8), %r8
	decq	%rdi
	jnz	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
