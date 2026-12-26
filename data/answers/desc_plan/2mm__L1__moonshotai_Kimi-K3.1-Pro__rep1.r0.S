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

	/* Preserve the dimensions and scratch-matrix pointer. */
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	movq	%r8, %rbx		/* tmp */

	/* Preserve scalar and vector forms of alpha and beta. */
	vbroadcastsd	%xmm0, %ymm14
	vbroadcastsd	%xmm1, %ymm15

	/*
	 * Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j].
	 */
	movq	%r9, %r8		/* current A row */
	movq	%rbx, %r11		/* current tmp row */
	movq	16(%rbp), %r9		/* B base pointer */
	movq	%r13, %rsi
	shlq	$3, %rsi		/* B row stride in bytes */
	xorl	%edi, %edi		/* i = 0 */

.Lphase1_row:
	xorl	%ecx, %ecx		/* j = 0 */

.Lphase1_vector_test:
	movq	%r13, %rdx
	subq	%rcx, %rdx
	cmpq	$4, %rdx
	jb	.Lphase1_tail

	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		/* k = 0 */
	leaq	(%r9,%rcx,8), %r10	/* &B[0][j] */

.Lphase1_vector_k:
	vbroadcastsd	(%r8,%rax,8), %ymm1
	vmovupd	(%r10), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%rsi, %r10
	incq	%rax
	cmpq	%r14, %rax
	jb	.Lphase1_vector_k

	vmulpd	%ymm14, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rcx,8)
	addq	$4, %rcx
	jmp	.Lphase1_vector_test

.Lphase1_tail:
	cmpq	%r13, %rcx
	jae	.Lphase1_row_done

	vxorpd	%xmm0, %xmm0, %xmm0
	xorl	%eax, %eax		/* k = 0 */
	leaq	(%r9,%rcx,8), %r10	/* &B[0][j] */

.Lphase1_scalar_k:
	vmovsd	(%r8,%rax,8), %xmm1
	vmovsd	(%r10), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	%rsi, %r10
	incq	%rax
	cmpq	%r14, %rax
	jb	.Lphase1_scalar_k

	vmulsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rcx,8)
	incq	%rcx
	jmp	.Lphase1_tail

.Lphase1_row_done:
	leaq	(%r8,%r14,8), %r8	/* advance A by one row */
	leaq	(%r11,%r13,8), %r11	/* advance tmp by one row */
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lphase1_row

	/*
	 * Phase 2:
	 * D[i][j] = beta * D[i][j] + sum_q tmp[i][q] * C[q][j].
	 */
	movq	%rbx, %r8		/* current tmp row */
	movq	32(%rbp), %r11		/* current D row */
	movq	24(%rbp), %r9		/* C base pointer */
	movq	%r15, %rsi
	shlq	$3, %rsi		/* C row stride in bytes */
	xorl	%edi, %edi		/* i = 0 */

.Lphase2_row:
	xorl	%ecx, %ecx		/* j = 0 */

.Lphase2_vector_test:
	movq	%r15, %rdx
	subq	%rcx, %rdx
	cmpq	$4, %rdx
	jb	.Lphase2_tail

	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		/* q = 0 */
	leaq	(%r9,%rcx,8), %r10	/* &C[0][j] */

.Lphase2_vector_q:
	vbroadcastsd	(%r8,%rax,8), %ymm1
	vmovupd	(%r10), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%rsi, %r10
	incq	%rax
	cmpq	%r13, %rax
	jb	.Lphase2_vector_q

	vmovupd	(%r11,%rcx,8), %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rcx,8)
	addq	$4, %rcx
	jmp	.Lphase2_vector_test

.Lphase2_tail:
	cmpq	%r15, %rcx
	jae	.Lphase2_row_done

	vxorpd	%xmm0, %xmm0, %xmm0
	xorl	%eax, %eax		/* q = 0 */
	leaq	(%r9,%rcx,8), %r10	/* &C[0][j] */

.Lphase2_scalar_q:
	vmovsd	(%r8,%rax,8), %xmm1
	vmovsd	(%r10), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	%rsi, %r10
	incq	%rax
	cmpq	%r13, %rax
	jb	.Lphase2_scalar_q

	vmovsd	(%r11,%rcx,8), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rcx,8)
	incq	%rcx
	jmp	.Lphase2_tail

.Lphase2_row_done:
	leaq	(%r8,%r13,8), %r8	/* advance tmp by one row */
	leaq	(%r11,%r15,8), %r11	/* advance D by one row */
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lphase2_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
