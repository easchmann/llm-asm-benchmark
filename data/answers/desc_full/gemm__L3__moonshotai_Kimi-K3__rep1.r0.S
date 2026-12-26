	.text
	.p2align	5
	.globl	gemm
	.type	gemm, @function

/*
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * Arguments:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 *
 * The main kernel computes four rows and eight columns at a time.
 */
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* C */
	movq	%r8,  %rbx		/* A */
	movq	%r9,  %rbp		/* B */

	subq	$80, %rsp

	vmovsd	%xmm0, 0(%rsp)
	vmovsd	%xmm1, 8(%rsp)
	vbroadcastsd 0(%rsp), %ymm8	/* alpha */
	vbroadcastsd 8(%rsp), %ymm9	/* beta */

	movq	%r13, %rax
	andq	$-4, %rax
	movq	%rax, 48(%rsp)		/* largest multiple of 4 <= nj */

	movq	%r13, %rax
	andq	$-8, %rax
	movq	%rax, 64(%rsp)		/* largest multiple of 8 <= nj */

	xorl	%r10d, %r10d		/* i */

.Li_blocks:
	movq	%r12, %rax
	subq	%r10, %rax
	cmpq	$4, %rax
	jl	.Li_tail_check

	/* Save the starting addresses of the next four rows of A. */
	movq	%r10, %rax
	imulq	%r14, %rax
	leaq	(%rbx,%rax,8), %rdi
	movq	%rdi, 16(%rsp)
	leaq	(%rdi,%r14,8), %rsi
	movq	%rsi, 24(%rsp)
	leaq	(%rsi,%r14,8), %rdx
	movq	%rdx, 32(%rsp)
	leaq	(%rdx,%r14,8), %rax
	movq	%rax, 40(%rsp)

	/* Save the starting address of row i of C. */
	movq	%r10, %rax
	imulq	%r13, %rax
	leaq	(%r15,%rax,8), %rax
	movq	%rax, 56(%rsp)

	xorl	%r11d, %r11d		/* j */

	/* Four rows by eight columns. */
.Lj8_check:
	cmpq	64(%rsp), %r11
	jae	.Lj4_check

	movq	16(%rsp), %rdi
	movq	24(%rsp), %rsi
	movq	32(%rsp), %r8
	movq	40(%rsp), %r9
	leaq	(%rbp,%r11,8), %rcx
	xorl	%edx, %edx		/* k */

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7

.Lk8_loop:
	vmovupd	(%rcx), %ymm11		/* B[k][j:j+3] */
	vmovupd	32(%rcx), %ymm12	/* B[k][j+4:j+7] */

	vbroadcastsd (%rdi), %ymm10
	vmulpd	%ymm11, %ymm10, %ymm13
	vaddpd	%ymm13, %ymm0, %ymm0
	vmulpd	%ymm12, %ymm10, %ymm13
	vaddpd	%ymm13, %ymm4, %ymm4

	vbroadcastsd (%rsi), %ymm10
	vmulpd	%ymm11, %ymm10, %ymm13
	vaddpd	%ymm13, %ymm1, %ymm1
	vmulpd	%ymm12, %ymm10, %ymm13
	vaddpd	%ymm13, %ymm5, %ymm5

	vbroadcastsd (%r8), %ymm10
	vmulpd	%ymm11, %ymm10, %ymm13
	vaddpd	%ymm13, %ymm2, %ymm2
	vmulpd	%ymm12, %ymm10, %ymm13
	vaddpd	%ymm13, %ymm6, %ymm6

	vbroadcastsd (%r9), %ymm10
	vmulpd	%ymm11, %ymm10, %ymm13
	vaddpd	%ymm13, %ymm3, %ymm3
	vmulpd	%ymm12, %ymm10, %ymm13
	vaddpd	%ymm13, %ymm7, %ymm7

	addq	$8, %rdi
	addq	$8, %rsi
	addq	$8, %r8
	addq	$8, %r9
	leaq	(%rcx,%r13,8), %rcx

	incq	%rdx
	cmpq	%r14, %rdx
	jb	.Lk8_loop

	/* Compute the four C-row pointers. */
	movq	56(%rsp), %rax
	leaq	(%rax,%r13,8), %rcx
	leaq	(%rcx,%r13,8), %rdx
	leaq	(%rdx,%r13,8), %rdi

	/* C = alpha * product + beta * C, row 0. */
	vmulpd	%ymm8, %ymm0, %ymm0
	vmovupd	(%rax,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax,%r11,8)

	vmulpd	%ymm8, %ymm4, %ymm4
	vmovupd	32(%rax,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm4, %ymm4
	vmovupd	%ymm4, 32(%rax,%r11,8)

	/* Row 1. */
	vmulpd	%ymm8, %ymm1, %ymm1
	vmovupd	(%rcx,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%r11,8)

	vmulpd	%ymm8, %ymm5, %ymm5
	vmovupd	32(%rcx,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm5, %ymm5
	vmovupd	%ymm5, 32(%rcx,%r11,8)

	/* Row 2. */
	vmulpd	%ymm8, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%r11,8)

	vmulpd	%ymm8, %ymm6, %ymm6
	vmovupd	32(%rdx,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm6, %ymm6
	vmovupd	%ymm6, 32(%rdx,%r11,8)

	/* Row 3. */
	vmulpd	%ymm8, %ymm3, %ymm3
	vmovupd	(%rdi,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdi,%r11,8)

	vmulpd	%ymm8, %ymm7, %ymm7
	vmovupd	32(%rdi,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm7, %ymm7
	vmovupd	%ymm7, 32(%rdi,%r11,8)

	addq	$8, %r11
	jmp	.Lj8_check

	/* Four rows by four columns, for a remaining group of four columns. */
.Lj4_check:
	cmpq	48(%rsp), %r11
	jae	.Lj1_check

	movq	16(%rsp), %rdi
	movq	24(%rsp), %rsi
	movq	32(%rsp), %r8
	movq	40(%rsp), %r9
	leaq	(%rbp,%r11,8), %rcx
	xorl	%edx, %edx		/* k */

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

.Lk4_loop:
	vmovupd	(%rcx), %ymm11

	vbroadcastsd (%rdi), %ymm10
	vmulpd	%ymm11, %ymm10, %ymm12
	vaddpd	%ymm12, %ymm0, %ymm0

	vbroadcastsd (%rsi), %ymm10
	vmulpd	%ymm11, %ymm10, %ymm12
	vaddpd	%ymm12, %ymm1, %ymm1

	vbroadcastsd (%r8), %ymm10
	vmulpd	%ymm11, %ymm10, %ymm12
	vaddpd	%ymm12, %ymm2, %ymm2

	vbroadcastsd (%r9), %ymm10
	vmulpd	%ymm11, %ymm10, %ymm12
	vaddpd	%ymm12, %ymm3, %ymm3

	addq	$8, %rdi
	addq	$8, %rsi
	addq	$8, %r8
	addq	$8, %r9
	leaq	(%rcx,%r13,8), %rcx

	incq	%rdx
	cmpq	%r14, %rdx
	jb	.Lk4_loop

	movq	56(%rsp), %rax
	leaq	(%rax,%r13,8), %rcx
	leaq	(%rcx,%r13,8), %rdx
	leaq	(%rdx,%r13,8), %rdi

	vmulpd	%ymm8, %ymm0, %ymm0
	vmovupd	(%rax,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax,%r11,8)

	vmulpd	%ymm8, %ymm1, %ymm1
	vmovupd	(%rcx,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%r11,8)

	vmulpd	%ymm8, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%r11,8)

	vmulpd	%ymm8, %ymm3, %ymm3
	vmovupd	(%rdi,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdi,%r11,8)

	addq	$4, %r11
	jmp	.Lj4_check

	/* Scalar remainder columns for the four-row block. */
.Lj1_check:
	cmpq	%r13, %r11
	jae	.Lblock_done

	movq	16(%rsp), %rdi
	movq	24(%rsp), %rsi
	movq	32(%rsp), %r8
	movq	40(%rsp), %r9
	leaq	(%rbp,%r11,8), %rcx
	xorl	%edx, %edx		/* k */

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

.Lk1_loop:
	vmovsd	(%rcx), %xmm11

	vmovsd	(%rdi), %xmm10
	vmulsd	%xmm11, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm0, %xmm0

	vmovsd	(%rsi), %xmm10
	vmulsd	%xmm11, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm1, %xmm1

	vmovsd	(%r8), %xmm10
	vmulsd	%xmm11, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm2, %xmm2

	vmovsd	(%r9), %xmm10
	vmulsd	%xmm11, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm3, %xmm3

	addq	$8, %rdi
	addq	$8, %rsi
	addq	$8, %r8
	addq	$8, %r9
	leaq	(%rcx,%r13,8), %rcx

	incq	%rdx
	cmpq	%r14, %rdx
	jb	.Lk1_loop

	movq	56(%rsp), %rax
	leaq	(%rax,%r13,8), %rcx
	leaq	(%rcx,%r13,8), %rdx
	leaq	(%rdx,%r13,8), %rdi

	vmulsd	%xmm8, %xmm0, %xmm0
	vmovsd	(%rax,%r11,8), %xmm10
	vmulsd	%xmm9, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax,%r11,8)

	vmulsd	%xmm8, %xmm1, %xmm1
	vmovsd	(%rcx,%r11,8), %xmm10
	vmulsd	%xmm9, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%r11,8)

	vmulsd	%xmm8, %xmm2, %xmm2
	vmovsd	(%rdx,%r11,8), %xmm10
	vmulsd	%xmm9, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%r11,8)

	vmulsd	%xmm8, %xmm3, %xmm3
	vmovsd	(%rdi,%r11,8), %xmm10
	vmulsd	%xmm9, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdi,%r11,8)

	incq	%r11
	jmp	.Lj1_check

.Lblock_done:
	addq	$4, %r10
	jmp	.Li_blocks

	/* Fewer than four rows remain: process one row at a time. */
.Li_tail_check:
	cmpq	%r12, %r10
	jae	.Ldone

.Ltail_row:
	movq	%r10, %rax
	imulq	%r14, %rax
	leaq	(%rbx,%rax,8), %r8	/* current A row */

	movq	%r10, %rax
	imulq	%r13, %rax
	leaq	(%r15,%rax,8), %r9	/* current C row */

	xorl	%r11d, %r11d		/* j */

.Ltail_j4_check:
	cmpq	48(%rsp), %r11
	jae	.Ltail_j1_check

	movq	%r8, %rdi
	leaq	(%rbp,%r11,8), %rcx
	xorl	%edx, %edx		/* k */
	vxorpd	%ymm0, %ymm0, %ymm0

.Ltail_k4_loop:
	vmovupd	(%rcx), %ymm11
	vbroadcastsd (%rdi), %ymm10
	vmulpd	%ymm11, %ymm10, %ymm12
	vaddpd	%ymm12, %ymm0, %ymm0

	addq	$8, %rdi
	leaq	(%rcx,%r13,8), %rcx
	incq	%rdx
	cmpq	%r14, %rdx
	jb	.Ltail_k4_loop

	vmulpd	%ymm8, %ymm0, %ymm0
	vmovupd	(%r9,%r11,8), %ymm10
	vmulpd	%ymm9, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9,%r11,8)

	addq	$4, %r11
	jmp	.Ltail_j4_check

.Ltail_j1_check:
	cmpq	%r13, %r11
	jae	.Ltail_row_done

	movq	%r8, %rdi
	leaq	(%rbp,%r11,8), %rcx
	xorl	%edx, %edx		/* k */
	vxorpd	%ymm0, %ymm0, %ymm0

.Ltail_k1_loop:
	vmovsd	(%rcx), %xmm11
	vmovsd	(%rdi), %xmm10
	vmulsd	%xmm11, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm0, %xmm0

	addq	$8, %rdi
	leaq	(%rcx,%r13,8), %rcx
	incq	%rdx
	cmpq	%r14, %rdx
	jb	.Ltail_k1_loop

	vmulsd	%xmm8, %xmm0, %xmm0
	vmovsd	(%r9,%r11,8), %xmm10
	vmulsd	%xmm9, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%r11,8)

	incq	%r11
	jmp	.Ltail_j1_check

.Ltail_row_done:
	incq	%r10
	jmp	.Li_tail_check

.Ldone:
	vzeroupper
	addq	$80, %rsp

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
