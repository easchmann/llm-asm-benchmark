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

	/* Preserve the arguments in registers used throughout the function. */
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	movq	%r8, %rbx		/* tmp */

	vbroadcastsd	%xmm0, %ymm14	/* alpha in all lanes */
	vbroadcastsd	%xmm1, %ymm15	/* beta in all lanes */

	/*
	 * First stage: tmp[i,j] = alpha * sum_k A[i,k] * B[k,j].
	 * rdi = current A row, rsi = current tmp row.
	 */
	movq	%r9, %rdi
	movq	%rbx, %rsi
	movq	%r12, %rdx		/* row counter */
	leaq	0(,%r13,8), %r9		/* B row stride in bytes */

.L_ab_row:
	xorl	%eax, %eax		/* j */

	/* Process sixteen columns at a time. */
.L_ab_16_test:
	leaq	16(%rax), %rcx
	cmpq	%r13, %rcx
	jg	.L_ab_4_test

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rdi, %r10		/* current A element */
	movq	16(%rbp), %r11		/* B */
	leaq	(%r11,%rax,8), %r11
	movq	%r14, %r8		/* k counter */

.L_ab_16_k:
	vbroadcastsd	(%r10), %ymm4

	vmulpd	0(%r11), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%r11), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	64(%r11), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	96(%r11), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$8, %r10
	addq	%r9, %r11
	decq	%r8
	jne	.L_ab_16_k

	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm14, %ymm1, %ymm1
	vmulpd	%ymm14, %ymm2, %ymm2
	vmulpd	%ymm14, %ymm3, %ymm3

	vmovupd	%ymm0, 0(%rsi,%rax,8)
	vmovupd	%ymm1, 32(%rsi,%rax,8)
	vmovupd	%ymm2, 64(%rsi,%rax,8)
	vmovupd	%ymm3, 96(%rsi,%rax,8)

	addq	$16, %rax
	jmp	.L_ab_16_test

	/* Process four columns at a time. */
.L_ab_4_test:
	leaq	4(%rax), %rcx
	cmpq	%r13, %rcx
	jg	.L_ab_scalar_test

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rdi, %r10
	movq	16(%rbp), %r11
	leaq	(%r11,%rax,8), %r11
	movq	%r14, %r8

.L_ab_4_k:
	vbroadcastsd	(%r10), %ymm4
	vmulpd	(%r11), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	addq	$8, %r10
	addq	%r9, %r11
	decq	%r8
	jne	.L_ab_4_k

	vmulpd	%ymm14, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi,%rax,8)

	addq	$4, %rax
	jmp	.L_ab_4_test

	/* Scalar column tail. */
.L_ab_scalar_test:
	cmpq	%r13, %rax
	jge	.L_ab_row_done

	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%rdi, %r10
	movq	16(%rbp), %r11
	leaq	(%r11,%rax,8), %r11
	movq	%r14, %r8

.L_ab_scalar_k:
	vmovsd	(%r10), %xmm4
	vmulsd	(%r11), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	addq	$8, %r10
	addq	%r9, %r11
	decq	%r8
	jne	.L_ab_scalar_k

	vmulsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)

	incq	%rax
	jmp	.L_ab_scalar_test

.L_ab_row_done:
	leaq	(%rdi,%r14,8), %rdi
	leaq	(%rsi,%r13,8), %rsi
	decq	%rdx
	jne	.L_ab_row

	/*
	 * Second stage: D[i,l] = beta * D[i,l]
	 *                      + sum_j tmp[i,j] * C[j,l].
	 * rdi = current tmp row, rsi = current D row.
	 */
	movq	%rbx, %rdi
	movq	32(%rbp), %rsi		/* D */
	movq	%r12, %rdx		/* row counter */
	leaq	0(,%r15,8), %r9		/* C row stride in bytes */

.L_d_row:
	xorl	%eax, %eax		/* l */

	/* Process sixteen columns at a time. */
.L_d_16_test:
	leaq	16(%rax), %rcx
	cmpq	%r15, %rcx
	jg	.L_d_4_test

	vmovupd	0(%rsi,%rax,8), %ymm0
	vmovupd	32(%rsi,%rax,8), %ymm1
	vmovupd	64(%rsi,%rax,8), %ymm2
	vmovupd	96(%rsi,%rax,8), %ymm3
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3

	movq	%rdi, %r10		/* current tmp element */
	movq	24(%rbp), %r11		/* C */
	leaq	(%r11,%rax,8), %r11
	movq	%r13, %r8		/* j counter */

.L_d_16_j:
	vbroadcastsd	(%r10), %ymm4

	vmulpd	0(%r11), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%r11), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	64(%r11), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	96(%r11), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$8, %r10
	addq	%r9, %r11
	decq	%r8
	jne	.L_d_16_j

	vmovupd	%ymm0, 0(%rsi,%rax,8)
	vmovupd	%ymm1, 32(%rsi,%rax,8)
	vmovupd	%ymm2, 64(%rsi,%rax,8)
	vmovupd	%ymm3, 96(%rsi,%rax,8)

	addq	$16, %rax
	jmp	.L_d_16_test

	/* Process four columns at a time. */
.L_d_4_test:
	leaq	4(%rax), %rcx
	cmpq	%r15, %rcx
	jg	.L_d_scalar_test

	vmovupd	(%rsi,%rax,8), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0

	movq	%rdi, %r10
	movq	24(%rbp), %r11
	leaq	(%r11,%rax,8), %r11
	movq	%r13, %r8

.L_d_4_j:
	vbroadcastsd	(%r10), %ymm4
	vmulpd	(%r11), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	addq	$8, %r10
	addq	%r9, %r11
	decq	%r8
	jne	.L_d_4_j

	vmovupd	%ymm0, (%rsi,%rax,8)

	addq	$4, %rax
	jmp	.L_d_4_test

	/* Scalar column tail. */
.L_d_scalar_test:
	cmpq	%r15, %rax
	jge	.L_d_row_done

	vmovsd	(%rsi,%rax,8), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0

	movq	%rdi, %r10
	movq	24(%rbp), %r11
	leaq	(%r11,%rax,8), %r11
	movq	%r13, %r8

.L_d_scalar_j:
	vmovsd	(%r10), %xmm4
	vmulsd	(%r11), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	addq	$8, %r10
	addq	%r9, %r11
	decq	%r8
	jne	.L_d_scalar_j

	vmovsd	%xmm0, (%rsi,%rax,8)

	incq	%rax
	jmp	.L_d_scalar_test

.L_d_row_done:
	leaq	(%rdi,%r13,8), %rdi
	leaq	(%rsi,%r15,8), %rsi
	decq	%rdx
	jne	.L_d_row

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
