	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp

	/* Save alpha and beta, then replicate them across YMM registers. */
	vmovsd	%xmm0, -48(%rbp)
	vmovsd	%xmm1, -56(%rbp)
	vbroadcastsd	-48(%rbp), %ymm14
	vbroadcastsd	-56(%rbp), %ymm15

	movq	16(%rbp), %r10		/* B */
	movq	24(%rbp), %r11		/* C */
	movq	32(%rbp), %rbx		/* D */

	/* Phase 1: tmp[i,j] = alpha * sum_k A[i,k] * B[k,j]. */
	xorl	%r12d, %r12d		/* i = 0 */
	testq	%rdi, %rdi
	jle	.Ldone

.Lp1_row:
	movq	%r12, %rax
	imulq	%rdx, %rax
	leaq	(%r9,%rax,8), %r15	/* A row i */
	xorl	%r13d, %r13d		/* j = 0 */

.Lp1_vec_test:
	leaq	4(%r13), %rax
	cmpq	%rsi, %rax
	jg	.Lp1_scalar_test

	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r10,%r13,8), %rax	/* &B[0,j] */
	xorl	%r14d, %r14d		/* k = 0 */

.Lp1_vec_k_test:
	cmpq	%rdx, %r14
	jge	.Lp1_vec_k_done

	vbroadcastsd	(%r15,%r14,8), %ymm2
	vmovupd	(%rax), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	leaq	(%rax,%rsi,8), %rax	/* next B row */
	incq	%r14
	jmp	.Lp1_vec_k_test

.Lp1_vec_k_done:
	vmulpd	%ymm14, %ymm0, %ymm0
	movq	%r12, %rax
	imulq	%rsi, %rax
	addq	%r13, %rax
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %r13
	jmp	.Lp1_vec_test

.Lp1_scalar_test:
	cmpq	%rsi, %r13
	jge	.Lp1_next_row

	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r10,%r13,8), %rax	/* &B[0,j] */
	xorl	%r14d, %r14d		/* k = 0 */

.Lp1_scalar_k_test:
	cmpq	%rdx, %r14
	jge	.Lp1_scalar_k_done

	vmovsd	(%r15,%r14,8), %xmm2
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	leaq	(%rax,%rsi,8), %rax
	incq	%r14
	jmp	.Lp1_scalar_k_test

.Lp1_scalar_k_done:
	vmulsd	%xmm14, %xmm0, %xmm0
	movq	%r12, %rax
	imulq	%rsi, %rax
	addq	%r13, %rax
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%r13
	jmp	.Lp1_scalar_test

.Lp1_next_row:
	incq	%r12
	cmpq	%rdi, %r12
	jl	.Lp1_row

	/* Phase 2: D[i,l] = beta*D[i,l] + sum_j tmp[i,j]*C[j,l]. */
	xorl	%r12d, %r12d		/* i = 0 */

.Lp2_row:
	movq	%r12, %rax
	imulq	%rsi, %rax
	leaq	(%r8,%rax,8), %r15	/* tmp row i */
	xorl	%r13d, %r13d		/* l = 0 */

.Lp2_vec_test:
	leaq	4(%r13), %rax
	cmpq	%rcx, %rax
	jg	.Lp2_scalar_test

	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r11,%r13,8), %rax	/* &C[0,l] */
	xorl	%r14d, %r14d		/* j = 0 */

.Lp2_vec_j_test:
	cmpq	%rsi, %r14
	jge	.Lp2_vec_j_done

	vbroadcastsd	(%r15,%r14,8), %ymm2
	vmovupd	(%rax), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	leaq	(%rax,%rcx,8), %rax	/* next C row */
	incq	%r14
	jmp	.Lp2_vec_j_test

.Lp2_vec_j_done:
	movq	%r12, %rax
	imulq	%rcx, %rax
	addq	%r13, %rax
	leaq	(%rbx,%rax,8), %rax	/* &D[i,l] */
	vmovupd	(%rax), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
	addq	$4, %r13
	jmp	.Lp2_vec_test

.Lp2_scalar_test:
	cmpq	%rcx, %r13
	jge	.Lp2_next_row

	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r11,%r13,8), %rax	/* &C[0,l] */
	xorl	%r14d, %r14d		/* j = 0 */

.Lp2_scalar_j_test:
	cmpq	%rsi, %r14
	jge	.Lp2_scalar_j_done

	vmovsd	(%r15,%r14,8), %xmm2
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	leaq	(%rax,%rcx,8), %rax
	incq	%r14
	jmp	.Lp2_scalar_j_test

.Lp2_scalar_j_done:
	movq	%r12, %rax
	imulq	%rcx, %rax
	addq	%r13, %rax
	leaq	(%rbx,%rax,8), %rax	/* &D[i,l] */
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	incq	%r13
	jmp	.Lp2_scalar_test

.Lp2_next_row:
	incq	%r12
	cmpq	%rdi, %r12
	jl	.Lp2_row

.Ldone:
	vzeroupper
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
