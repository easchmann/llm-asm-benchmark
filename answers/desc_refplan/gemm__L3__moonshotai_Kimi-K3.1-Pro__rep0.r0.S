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

.Lscale_vector:
	cmpq	%rbx, %rax
	jae	.Lscale_scalar
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vector

.Lscale_scalar:
	cmpq	%rsi, %rax
	jae	.Lscale_done
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_scalar

.Lscale_done:
	/* Accumulate alpha * A[i][k] * B[k][j] for increasing k. */
	xorl	%r11d, %r11d
	movq	%r9, %r10

.Lk_loop:
	cmpq	%rdx, %r11
	jae	.Lrow_done

	/* xmm2/ymm2 contain alpha * A[i][k]. */
	vmulsd	(%r8,%r11,8), %xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax

.Laccum_vector:
	cmpq	%rbx, %rax
	jae	.Laccum_scalar
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Laccum_vector

.Laccum_scalar:
	cmpq	%rsi, %rax
	jae	.Laccum_done
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rcx,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)
	incq	%rax
	jmp	.Laccum_scalar

.Laccum_done:
	/* Advance to row k+1 of B. */
	leaq	(%r10,%rsi,8), %r10
	incq	%r11
	jmp	.Lk_loop

.Lrow_done:
	/* Advance to the next rows of C and A. */
	leaq	(%rcx,%rsi,8), %rcx
	leaq	(%r8,%rdx,8), %r8
	decq	%rdi
	jne	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
