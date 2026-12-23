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
	subq	$72, %rsp

	/*
	 * Local frame, relative to rbp:
	 *   -48:  A row stride, 8*nk
	 *   -56:  B/tmp row stride, 8*nj
	 *   -64:  C/D row stride, 8*nl
	 *   -72:  nj & ~3
	 *   -80:  nl & ~3
	 *   -88:  outer-row countdown
	 *   -96:  current A or tmp row base
	 *   -104: current tmp or D row base
	 */

	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	movq	%r8, %rbx		/* tmp */
					/* r9 already holds A */
	movq	16(%rbp), %r8		/* B */
	movq	24(%rbp), %r10		/* C */
	movq	32(%rbp), %r11		/* D */

	vbroadcastsd	%xmm0, %ymm14	/* alpha */
	vbroadcastsd	%xmm1, %ymm15	/* beta */

	leaq	(,%r14,8), %rax
	movq	%rax, -48(%rbp)		/* A row stride */
	leaq	(,%r13,8), %rax
	movq	%rax, -56(%rbp)		/* B and tmp row stride */
	leaq	(,%r15,8), %rax
	movq	%rax, -64(%rbp)		/* C and D row stride */

	movq	%r13, %rax
	andq	$-4, %rax
	movq	%rax, -72(%rbp)		/* nj4 */
	movq	%r15, %rax
	andq	$-4, %rax
	movq	%rax, -80(%rbp)		/* nl4 */

	/* Stage 1: tmp = alpha * A * B. */
	movq	%r9, -96(%rbp)		/* current A row */
	movq	%rbx, -104(%rbp)	/* current tmp row */
	movq	%r12, -88(%rbp)

.Ls1_row:
	xorl	%esi, %esi		/* j = 0 */
	cmpq	-72(%rbp), %rsi
	jae	.Ls1_scalar_columns

.Ls1_vector_columns:
	movq	-96(%rbp), %rax		/* A[i,0] cursor */
	leaq	(%r8,%rsi,8), %rcx	/* B[0,j] cursor */
	movq	-104(%rbp), %rdi
	leaq	(%rdi,%rsi,8), %rdi	/* &tmp[i,j] */
	movq	%r14, %rdx		/* k countdown */
	vxorpd	%ymm2, %ymm2, %ymm2

.Ls1_vector_k:
	vbroadcastsd	(%rax), %ymm0
	vmovupd	(%rcx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	addq	$8, %rax
	addq	-56(%rbp), %rcx
	decq	%rdx
	jne	.Ls1_vector_k

	vmulpd	%ymm14, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi)

	addq	$4, %rsi
	cmpq	-72(%rbp), %rsi
	jb	.Ls1_vector_columns

.Ls1_scalar_columns:
	cmpq	%r13, %rsi
	jae	.Ls1_row_done

	movq	-96(%rbp), %rax		/* A[i,0] cursor */
	leaq	(%r8,%rsi,8), %rcx	/* B[0,j] cursor */
	movq	-104(%rbp), %rdi
	leaq	(%rdi,%rsi,8), %rdi	/* &tmp[i,j] */
	movq	%r14, %rdx		/* k countdown */
	vxorpd	%xmm2, %xmm2, %xmm2

.Ls1_scalar_k:
	vmovsd	(%rax), %xmm0
	vmovsd	(%rcx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	addq	$8, %rax
	addq	-56(%rbp), %rcx
	decq	%rdx
	jne	.Ls1_scalar_k

	vmulsd	%xmm14, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi)

	incq	%rsi
	jmp	.Ls1_scalar_columns

.Ls1_row_done:
	movq	-96(%rbp), %rax
	addq	-48(%rbp), %rax
	movq	%rax, -96(%rbp)		/* next A row */

	movq	-104(%rbp), %rax
	addq	-56(%rbp), %rax
	movq	%rax, -104(%rbp)	/* next tmp row */

	decq	-88(%rbp)
	jne	.Ls1_row

	/* Stage 2: D = tmp * C + beta * D_initial. */
	movq	%rbx, -96(%rbp)		/* current tmp row */
	movq	%r11, -104(%rbp)	/* current D row */
	movq	%r12, -88(%rbp)

.Ls2_row:
	xorl	%esi, %esi		/* j = 0 */
	cmpq	-80(%rbp), %rsi
	jae	.Ls2_scalar_columns

.Ls2_vector_columns:
	movq	-96(%rbp), %rax		/* tmp[i,0] cursor */
	leaq	(%r10,%rsi,8), %rcx	/* C[0,j] cursor */
	movq	-104(%rbp), %rdi
	leaq	(%rdi,%rsi,8), %rdi	/* &D[i,j] */
	movq	%r13, %rdx		/* q countdown */

	vmovupd	(%rdi), %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2

.Ls2_vector_q:
	vbroadcastsd	(%rax), %ymm0
	vmovupd	(%rcx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	addq	$8, %rax
	addq	-64(%rbp), %rcx
	decq	%rdx
	jne	.Ls2_vector_q

	vmovupd	%ymm2, (%rdi)

	addq	$4, %rsi
	cmpq	-80(%rbp), %rsi
	jb	.Ls2_vector_columns

.Ls2_scalar_columns:
	cmpq	%r15, %rsi
	jae	.Ls2_row_done

	movq	-96(%rbp), %rax		/* tmp[i,0] cursor */
	leaq	(%r10,%rsi,8), %rcx	/* C[0,j] cursor */
	movq	-104(%rbp), %rdi
	leaq	(%rdi,%rsi,8), %rdi	/* &D[i,j] */
	movq	%r13, %rdx		/* q countdown */

	vmovsd	(%rdi), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2

.Ls2_scalar_q:
	vmovsd	(%rax), %xmm0
	vmovsd	(%rcx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	addq	$8, %rax
	addq	-64(%rbp), %rcx
	decq	%rdx
	jne	.Ls2_scalar_q

	vmovsd	%xmm2, (%rdi)

	incq	%rsi
	jmp	.Ls2_scalar_columns

.Ls2_row_done:
	movq	-96(%rbp), %rax
	addq	-56(%rbp), %rax
	movq	%rax, -96(%rbp)		/* next tmp row */

	movq	-104(%rbp), %rax
	addq	-64(%rbp), %rax
	movq	%rax, -104(%rbp)	/* next D row */

	decq	-88(%rbp)
	jne	.Ls2_row

	vzeroupper
	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
