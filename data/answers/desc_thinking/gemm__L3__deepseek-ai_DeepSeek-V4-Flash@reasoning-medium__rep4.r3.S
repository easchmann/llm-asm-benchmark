	.text
	.globl	gemm

/* void gemm(long ni, long nj, long nk,
            double alpha, double beta,
            double *C, const double *A, const double *B) */
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	/* Store alpha and beta on our stack */
	vmovsd	%xmm0, (%rsp)     /* alpha */
	vmovsd	%xmm1, 8(%rsp)    /* beta */

	/* Save non-volatile argument registers */
	movq	%rdi, %r12        /* ni */
	movq	%rsi, %r13        /* nj */
	movq	%rdx, %r14        /* nk */
	movq	%rcx, %r15        /* C */
	movq	%r8,  %rbx        /* A */
	movq	%r9,  %rbp        /* B */

	/* r9 = nj * 8, stride between rows of B in bytes */
	leaq	(,%r13,8), %r9

	/* i loop */
	xorq	%r10, %r10
.Li_loop:
	cmpq	%r12, %r10
	jge	.Ldone

	/* rowA = A + i * nk */
	movq	%r10, %rax
	imulq	%r14, %rax
	leaq	(%rbx,%rax,8), %rdx

	/* rowC = C + i * nj */
	movq	%r10, %rax
	imulq	%r13, %rax
	leaq	(%r15,%rax,8), %rcx

	/* j loop, vector part: 4 columns at a time */
	xorq	%r11, %r11
.Lj_loop:
	leaq	4(%r11), %rax
	cmpq	%r13, %rax
	jg	.Lj_tail

	/* rdi = &C[i][j] */
	leaq	(%rcx,%r11,8), %rdi

	/* rowA = A + i * nk  (recompute because rdx was clobbered) */
	movq	%r10, %rax
	imulq	%r14, %rax
	leaq	(%rbx,%rax,8), %rdx

	/* ymm0 = beta * C[i][j..j+3] */
	vmovupd	(%rdi), %ymm0
	vbroadcastsd 8(%rsp), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0

	/* k loop */
	xorq	%rsi, %rsi
	leaq	(%rbp,%r11,8), %r8   /* r8 = &B[0][j] */
.Lk_loop:
	cmpq	%r14, %rsi
	jge	.Lk_done

	/* xmm2 = A[i][k] * alpha */
	vmovsd	(%rdx), %xmm2
	vmulsd	(%rsp), %xmm2, %xmm2

	/* broadcast alpha*A[i][k] */
	vbroadcastsd %xmm2, %ymm3

	/* ymm4 = B[k][j..j+3] */
	vmovupd	(%r8), %ymm4

	/* accumulate */
	vmulpd	%ymm3, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	addq	$8, %rdx          /* next k in A row */
	addq	%r9, %r8          /* next k row in B */
	incq	%rsi
	jmp	.Lk_loop
.Lk_done:
	vmovupd	%ymm0, (%rdi)

	addq	$4, %r11
	jmp	.Lj_loop

	/* Scalar tail for remaining columns */
.Lj_tail:
	cmpq	%r13, %r11
	jge	.Lnext_i

.Ltail_scalar:
	/* recompute rowA (rdx may have been clobbered) */
	movq	%r10, %rax
	imulq	%r14, %rax
	leaq	(%rbx,%rax,8), %rdx

	/* rdi = &C[i][j] */
	leaq	(%rcx,%r11,8), %rdi

	/* xmm0 = beta * C[i][j] */
	vmovsd	(%rdi), %xmm0
	vmulsd	8(%rsp), %xmm0, %xmm0

	/* xmm3 = 0 (accumulator) */
	vxorpd	%xmm3, %xmm3, %xmm3

	/* r8 = &B[0][j] */
	leaq	(%rbp,%r11,8), %r8
	xorq	%rsi, %rsi

.Ltail_k:
	cmpq	%r14, %rsi
	jge	.Ltail_k_done

	/* xmm4 = alpha * A[i][k] */
	vmovsd	(%rdx), %xmm4
	vmulsd	(%rsp), %xmm4, %xmm4

	/* xmm5 = B[k][j] */
	vmovsd	(%r8), %xmm5

	/* xmm3 += xmm4 * xmm5 */
	vmulsd	%xmm5, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3

	addq	$8, %rdx
	addq	%r9, %r8
	incq	%rsi
	jmp	.Ltail_k
.Ltail_k_done:
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)

	incq	%r11
	cmpq	%r13, %r11
	jl	.Ltail_scalar

.Lnext_i:
	incq	%r10
	jmp	.Li_loop

.Ldone:
	vzeroupper
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.section .note.GNU-stack,"",@progbits
