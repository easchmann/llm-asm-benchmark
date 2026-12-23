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

	/* Local slots: alpha, beta, and the original tmp base. */
	vmovsd	%xmm0, -48(%rbp)
	vmovsd	%xmm1, -56(%rbp)
	movq	%r8, -64(%rbp)

	vbroadcastsd	-48(%rbp), %ymm15
	vbroadcastsd	-56(%rbp), %ymm14

	/* Pass 1: tmp = alpha * A * B. */
	movq	%rdi, %r14		/* ni */
	movq	%r9, %rbx		/* current A row */
	movq	%r8, %r12		/* current tmp row */
	movq	16(%rbp), %r13		/* B base */
	leaq	0(,%rdx,8), %r15	/* nk_bytes */
	leaq	0(,%rsi,8), %rdx	/* nj_bytes */
	movq	%r14, %rax		/* rows remaining */

.Lpass1_row:
	movq	%rdx, %r8		/* output bytes remaining */
	movq	%r12, %r9		/* tmp output pointer */
	movq	%r13, %r10		/* B[0][j] */

	cmpq	$32, %r8
	jb	.Lpass1_tail_test

.Lpass1_vector:
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rbx, %rdi		/* A[i][0] */
	movq	%r10, %r11		/* B[0][j] */
	movq	%r15, %rsi		/* nk_bytes */

.Lpass1_vector_k:
	vbroadcastsd	(%rdi), %ymm1
	vmovupd	(%r11), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$8, %rdi
	addq	%rdx, %r11
	subq	$8, %rsi
	jne	.Lpass1_vector_k

	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9)
	addq	$32, %r9
	addq	$32, %r10
	subq	$32, %r8
	cmpq	$32, %r8
	jae	.Lpass1_vector

.Lpass1_tail_test:
	testq	%r8, %r8
	jz	.Lpass1_row_done

.Lpass1_scalar:
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%rbx, %rdi
	movq	%r10, %r11
	movq	%r15, %rsi

.Lpass1_scalar_k:
	vmovsd	(%rdi), %xmm1
	vmulsd	(%r11), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %rdi
	addq	%rdx, %r11
	subq	$8, %rsi
	jne	.Lpass1_scalar_k

	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9)
	addq	$8, %r9
	addq	$8, %r10
	subq	$8, %r8
	jne	.Lpass1_scalar

.Lpass1_row_done:
	addq	%r15, %rbx		/* next A row */
	addq	%rdx, %r12		/* next tmp row */
	decq	%rax
	jne	.Lpass1_row

	/* Pass 2: D = beta * D + tmp * C. */
	movq	%rdx, %r15		/* nj_bytes */
	leaq	0(,%rcx,8), %rdx	/* nl_bytes */
	movq	-64(%rbp), %rbx		/* current tmp row */
	movq	32(%rbp), %r12		/* current D row */
	movq	24(%rbp), %r13		/* C base */
	movq	%r14, %rax		/* rows remaining */

.Lpass2_row:
	movq	%rdx, %r8		/* output bytes remaining */
	movq	%r12, %r9		/* D output pointer */
	movq	%r13, %r10		/* C[0][j] */

	cmpq	$32, %r8
	jb	.Lpass2_tail_test

.Lpass2_vector:
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rbx, %rdi		/* tmp[i][0] */
	movq	%r10, %r11		/* C[0][j] */
	movq	%r15, %rsi		/* nj_bytes */

.Lpass2_vector_k:
	vbroadcastsd	(%rdi), %ymm1
	vmovupd	(%r11), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$8, %rdi
	addq	%rdx, %r11
	subq	$8, %rsi
	jne	.Lpass2_vector_k

	vmovupd	(%r9), %ymm2
	vmulpd	%ymm14, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%r9)
	addq	$32, %r9
	addq	$32, %r10
	subq	$32, %r8
	cmpq	$32, %r8
	jae	.Lpass2_vector

.Lpass2_tail_test:
	testq	%r8, %r8
	jz	.Lpass2_row_done

.Lpass2_scalar:
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%rbx, %rdi
	movq	%r10, %r11
	movq	%r15, %rsi

.Lpass2_scalar_k:
	vmovsd	(%rdi), %xmm1
	vmulsd	(%r11), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %rdi
	addq	%rdx, %r11
	subq	$8, %rsi
	jne	.Lpass2_scalar_k

	vmovsd	(%r9), %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)
	addq	$8, %r9
	addq	$8, %r10
	subq	$8, %r8
	jne	.Lpass2_scalar

.Lpass2_row_done:
	addq	%r15, %rbx		/* next tmp row */
	addq	%rdx, %r12		/* next D row */
	decq	%rax
	jne	.Lpass2_row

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
