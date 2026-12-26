/* 2mm:  tmp = alpha*A*B ;  D = beta*D + tmp*C
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta, double *tmp,
 *          const double *A, const double *B, const double *C, double *D)
 *
 * rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
 * stack: B, C, D
 *
 * Loop order is kept as (i,k,j) / (i,k,l) with j/l vectorized, so each
 * output element accumulates over k in the same sequential order as the
 * canonical scalar implementation.
 */
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* return address at 48(%rsp); stack args follow */
	movq	56(%rsp), %r10		/* B */
	movq	64(%rsp), %r11		/* C */
	movq	72(%rsp), %rbx		/* D */
	subq	$48, %rsp
	/*  0(%rsp) : pA (A + i*nk)
	 *  8(%rsp) : nj & -4
	 * 16(%rsp) : nj & -8
	 * 24(%rsp) : nl & -4
	 * 32(%rsp) : nl & -8
	 */

	vmovapd	%xmm0, %xmm15		/* alpha */
	vmovapd	%xmm1, %xmm14		/* beta  */

	movq	%rsi, %rax
	andq	$-4, %rax
	movq	%rax, 8(%rsp)
	movq	%rsi, %rax
	andq	$-8, %rax
	movq	%rax, 16(%rsp)
	movq	%rcx, %rax
	andq	$-4, %rax
	movq	%rax, 24(%rsp)
	movq	%rcx, %rax
	andq	$-8, %rax
	movq	%rax, 32(%rsp)

/* ======================================================================
 * Phase 1:  tmp[i][j] = sum_k (alpha*A[i][k]) * B[k][j]
 * ====================================================================== */
	xorq	%r12, %r12		/* i = 0 */
.P1_i:
	cmpq	%rdi, %r12
	jae	.P1_done

	/* r13 = &tmp[i][0] */
	movq	%r12, %r13
	imulq	%rsi, %r13
	shlq	$3, %r13
	addq	%r8, %r13

	/* ---- zero tmp row ---- */
	vxorpd	%xmm0, %xmm0, %xmm0
	xorq	%r15, %r15
	movq	16(%rsp), %rax		/* nj8 */
.P1_z8:
	cmpq	%rax, %r15
	jae	.P1_z8e
	vmovupd	%ymm0, (%r13,%r15,8)
	vmovupd	%ymm0, 32(%r13,%r15,8)
	addq	$8, %r15
	jmp	.P1_z8
.P1_z8e:
	movq	8(%rsp), %rax		/* nj4 */
	cmpq	%rax, %r15
	jae	.P1_z1
	vmovupd	%ymm0, (%r13,%r15,8)
	addq	$4, %r15
.P1_z1:
	cmpq	%rsi, %r15
	jae	.P1_zd
	vmovsd	%xmm0, (%r13,%r15,8)
	incq	%r15
	jmp	.P1_z1
.P1_zd:

	/* pA = A + i*nk */
	movq	%r12, %rax
	imulq	%rdx, %rax
	shlq	$3, %rax
	addq	%r9, %rax
	movq	%rax, 0(%rsp)

	movq	%r10, %rbp		/* pB = &B[0][0] */
	xorq	%r14, %r14		/* k = 0 */
.P1_k:
	cmpq	%rdx, %r14
	jae	.P1_kd

	movq	0(%rsp), %rax
	vmovsd	(%rax,%r14,8), %xmm0		/* A[i][k] */
	vmulsd	%xmm15, %xmm0, %xmm0		/* * alpha  */
	vbroadcastsd %xmm0, %ymm1		/* s */

	xorq	%r15, %r15		/* j = 0 */
	movq	16(%rsp), %rax		/* nj8 */
.P1_j8:
	cmpq	%rax, %r15
	jae	.P1_j8e
	vmovupd	(%rbp,%r15,8), %ymm2
	vmovupd	32(%rbp,%r15,8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%r13,%r15,8), %ymm2, %ymm2
	vaddpd	32(%r13,%r15,8), %ymm3, %ymm3
	vmovupd	%ymm2, (%r13,%r15,8)
	vmovupd	%ymm3, 32(%r13,%r15,8)
	addq	$8, %r15
	jmp	.P1_j8
.P1_j8e:
	movq	8(%rsp), %rax		/* nj4 */
	cmpq	%rax, %r15
	jae	.P1_j1
	vmovupd	(%rbp,%r15,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r13,%r15,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%r15,8)
	addq	$4, %r15
.P1_j1:
	cmpq	%rsi, %r15
	jae	.P1_jd
	vmovsd	(%rbp,%r15,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r13,%r15,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%r15,8)
	incq	%r15
	jmp	.P1_j1
.P1_jd:
	/* pB += nj */
	movq	%rsi, %rax
	shlq	$3, %rax
	addq	%rax, %rbp
	incq	%r14
	jmp	.P1_k
.P1_kd:
	incq	%r12
	jmp	.P1_i
.P1_done:

/* ======================================================================
 * Phase 2:  D[i][l] = beta*D[i][l] + sum_k tmp[i][k] * C[k][l]
 * ====================================================================== */
	vbroadcastsd %xmm14, %ymm13		/* beta broadcast */

	xorq	%r12, %r12		/* i = 0 */
.P2_i:
	cmpq	%rdi, %r12
	jae	.P2_done

	/* r13 = &D[i][0] */
	movq	%r12, %r13
	imulq	%rcx, %r13
	shlq	$3, %r13
	addq	%rbx, %r13

	/* ---- D row *= beta ---- */
	xorq	%r15, %r15
	movq	32(%rsp), %rax		/* nl8 */
.P2_s8:
	cmpq	%rax, %r15
	jae	.P2_s8e
	vmovupd	(%r13,%r15,8), %ymm2
	vmovupd	32(%r13,%r15,8), %ymm3
	vmulpd	%ymm13, %ymm2, %ymm2
	vmulpd	%ymm13, %ymm3, %ymm3
	vmovupd	%ymm2, (%r13,%r15,8)
	vmovupd	%ymm3, 32(%r13,%r15,8)
	addq	$8, %r15
	jmp	.P2_s8
.P2_s8e:
	movq	24(%rsp), %rax		/* nl4 */
	cmpq	%rax, %r15
	jae	.P2_s1
	vmovupd	(%r13,%r15,8), %ymm2
	vmulpd	%ymm13, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%r15,8)
	addq	$4, %r15
.P2_s1:
	cmpq	%rcx, %r15
	jae	.P2_sd
	vmovsd	(%r13,%r15,8), %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%r15,8)
	incq	%r15
	jmp	.P2_s1
.P2_sd:

	/* r9 = &tmp[i][0]  (A no longer needed) */
	movq	%r12, %r9
	imulq	%rsi, %r9
	shlq	$3, %r9
	addq	%r8, %r9

	movq	%r11, %rbp		/* pC = &C[0][0] */
	xorq	%r14, %r14		/* k = 0 */
.P2_k:
	cmpq	%rsi, %r14		/* k < nj */
	jae	.P2_kd

	vbroadcastsd (%r9,%r14,8), %ymm1	/* s = tmp[i][k] */

	xorq	%r15, %r15		/* l = 0 */
	movq	32(%rsp), %rax		/* nl8 */
.P2_l8:
	cmpq	%rax, %r15
	jae	.P2_l8e
	vmovupd	(%rbp,%r15,8), %ymm2
	vmovupd	32(%rbp,%r15,8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%r13,%r15,8), %ymm2, %ymm2
	vaddpd	32(%r13,%r15,8), %ymm3, %ymm3
	vmovupd	%ymm2, (%r13,%r15,8)
	vmovupd	%ymm3, 32(%r13,%r15,8)
	addq	$8, %r15
	jmp	.P2_l8
.P2_l8e:
	movq	24(%rsp), %rax		/* nl4 */
	cmpq	%rax, %r15
	jae	.P2_l1
	vmovupd	(%rbp,%r15,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r13,%r15,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%r15,8)
	addq	$4, %r15
.P2_l1:
	cmpq	%rcx, %r15
	jae	.P2_ld
	vmovsd	(%rbp,%r15,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r13,%r15,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%r15,8)
	incq	%r15
	jmp	.P2_l1
.P2_ld:
	/* pC += nl */
	movq	%rcx, %rax
	shlq	$3, %rax
	addq	%rax, %rbp
	incq	%r14
	jmp	.P2_k
.P2_kd:
	incq	%r12
	jmp	.P2_i
.P2_done:

	vzeroupper
	addq	$48, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
