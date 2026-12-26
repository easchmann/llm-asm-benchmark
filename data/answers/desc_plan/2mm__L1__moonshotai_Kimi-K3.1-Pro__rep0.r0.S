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
	subq	$88, %rsp

	/* Preserve the scalar arguments and base pointers. */
	movq	%rdi, %r15		/* r15 = ni */
	movq	%rsi, %r14		/* r14 = nj */
	movq	%rdx, %r13		/* r13 = nk */
	movq	%rcx, %r11		/* r11 = nl */
	movq	%r8, %r12		/* r12 = tmp */
	movq	%r9, %rbx		/* rbx = A */

	movq	16(%rbp), %rax
	movq	%rax, -48(%rbp)		/* B */
	movq	24(%rbp), %rax
	movq	%rax, -56(%rbp)		/* C */
	movq	32(%rbp), %rax
	movq	%rax, -64(%rbp)		/* D */

	vmovsd	%xmm0, -72(%rbp)	/* alpha */
	vmovsd	%xmm1, -80(%rbp)	/* beta */

	/* Byte strides. */
	movq	%r13, %rax
	shlq	$3, %rax
	movq	%rax, -88(%rbp)		/* 8*nk: A row stride */

	movq	%r14, %rax
	shlq	$3, %rax
	movq	%rax, -96(%rbp)		/* 8*nj: B/tmp row stride */

	movq	%r11, %rax
	shlq	$3, %rax
	movq	%rax, -104(%rbp)	/* 8*nl: C/D row stride */

	movq	%r14, %rax
	andq	$-4, %rax
	movq	%rax, -112(%rbp)	/* nj rounded down to a multiple of 4 */

	movq	%r11, %rax
	andq	$-4, %rax
	movq	%rax, -120(%rbp)	/* nl rounded down to a multiple of 4 */

	/*
	 * Phase 1:
	 * tmp[i][j] = alpha * sum_k A[i][k] * B[k][j].
	 */
	vbroadcastsd	-72(%rbp), %ymm0
	movq	%rbx, %r9		/* current A row */
	movq	%r12, %r10		/* current tmp row */
	xorl	%edi, %edi		/* i = 0 */

.Lp1_row:
	cmpq	%r15, %rdi
	jge	.Lp1_done
	xorl	%esi, %esi		/* j = 0 */

.Lp1_vector_column:
	movq	-112(%rbp), %rax
	cmpq	%rax, %rsi
	jge	.Lp1_scalar_column

	vxorpd	%ymm1, %ymm1, %ymm1
	movq	%r9, %rcx		/* &A[i][0] */
	movq	-48(%rbp), %r8
	leaq	(%r8,%rsi,8), %r8	/* &B[0][j] */
	xorl	%edx, %edx		/* k = 0 */

.Lp1_vector_k:
	cmpq	%r13, %rdx
	jge	.Lp1_vector_k_done

	vbroadcastsd	(%rcx), %ymm2
	vmovupd	(%r8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	addq	$8, %rcx
	addq	-96(%rbp), %r8
	incq	%rdx
	jmp	.Lp1_vector_k

.Lp1_vector_k_done:
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r10,%rsi,8)
	addq	$4, %rsi
	jmp	.Lp1_vector_column

.Lp1_scalar_column:
	cmpq	%r14, %rsi
	jge	.Lp1_row_done

	vxorpd	%xmm1, %xmm1, %xmm1
	movq	%r9, %rcx		/* &A[i][0] */
	movq	-48(%rbp), %r8
	leaq	(%r8,%rsi,8), %r8	/* &B[0][j] */
	xorl	%edx, %edx		/* k = 0 */

.Lp1_scalar_k:
	cmpq	%r13, %rdx
	jge	.Lp1_scalar_k_done

	vmovsd	(%rcx), %xmm2
	vmulsd	(%r8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	addq	$8, %rcx
	addq	-96(%rbp), %r8
	incq	%rdx
	jmp	.Lp1_scalar_k

.Lp1_scalar_k_done:
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r10,%rsi,8)
	incq	%rsi
	jmp	.Lp1_scalar_column

.Lp1_row_done:
	addq	-88(%rbp), %r9
	addq	-96(%rbp), %r10
	incq	%rdi
	jmp	.Lp1_row

.Lp1_done:
	/*
	 * Phase 2:
	 * D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j].
	 */
	vbroadcastsd	-80(%rbp), %ymm0
	movq	%r12, %r9		/* current tmp row */
	movq	-64(%rbp), %r10		/* current D row */
	xorl	%edi, %edi		/* i = 0 */

.Lp2_row:
	cmpq	%r15, %rdi
	jge	.Lmm2_done
	xorl	%esi, %esi		/* j = 0 */

.Lp2_vector_column:
	movq	-120(%rbp), %rax
	cmpq	%rax, %rsi
	jge	.Lp2_scalar_column

	vxorpd	%ymm1, %ymm1, %ymm1
	movq	%r9, %rcx		/* &tmp[i][0] */
	movq	-56(%rbp), %r8
	leaq	(%r8,%rsi,8), %r8	/* &C[0][j] */
	xorl	%edx, %edx		/* k = 0 */

.Lp2_vector_k:
	cmpq	%r14, %rdx
	jge	.Lp2_vector_k_done

	vbroadcastsd	(%rcx), %ymm2
	vmovupd	(%r8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	addq	$8, %rcx
	addq	-104(%rbp), %r8
	incq	%rdx
	jmp	.Lp2_vector_k

.Lp2_vector_k_done:
	vmovupd	(%r10,%rsi,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%r10,%rsi,8)

	addq	$4, %rsi
	jmp	.Lp2_vector_column

.Lp2_scalar_column:
	cmpq	%r11, %rsi
	jge	.Lp2_row_done

	vxorpd	%xmm1, %xmm1, %xmm1
	movq	%r9, %rcx		/* &tmp[i][0] */
	movq	-56(%rbp), %r8
	leaq	(%r8,%rsi,8), %r8	/* &C[0][j] */
	xorl	%edx, %edx		/* k = 0 */

.Lp2_scalar_k:
	cmpq	%r14, %rdx
	jge	.Lp2_scalar_k_done

	vmovsd	(%rcx), %xmm2
	vmulsd	(%r8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	addq	$8, %rcx
	addq	-104(%rbp), %r8
	incq	%rdx
	jmp	.Lp2_scalar_k

.Lp2_scalar_k_done:
	vmovsd	(%r10,%rsi,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%rsi,8)

	incq	%rsi
	jmp	.Lp2_scalar_column

.Lp2_row_done:
	addq	-96(%rbp), %r9
	addq	-104(%rbp), %r10
	incq	%rdi
	jmp	.Lp2_row

.Lmm2_done:
	vzeroupper
	addq	$88, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
