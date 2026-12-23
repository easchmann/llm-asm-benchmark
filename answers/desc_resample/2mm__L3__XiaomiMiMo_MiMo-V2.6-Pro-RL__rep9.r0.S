/*
 *  mm2:  D := alpha * (A * B) * C + beta * D
 *
 *  void mm2(long ni, long nj, long nk, long nl,
 *           double alpha, double beta,
 *           double *tmp, const double *A, const double *B,
 *           const double *C, double *D);
 *
 *  System V AMD64 ABI:
 *      ni=rdi  nj=rsi  nk=rdx  nl=rcx
 *      alpha=xmm0  beta=xmm1
 *      tmp=r8  A=r9  B=[rsp+8]  C=[rsp+16]  D=[rsp+24]
 *
 *  Matrices are row major.  tmp (ni x nj) is scratch.
 */

	.text
	.globl	mm2
	.type	mm2, @function
	.p2align 4
mm2:
	/* --- prologue: save callee saved registers --- */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$40, %rsp

	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	movq	%r8,  %rbx		/* tmp */
	movq	%r9,  %rbp		/* A */

	movq	96(%rsp), %rax
	movq	%rax, 0(%rsp)		/* B */
	movq	104(%rsp), %rax
	movq	%rax, 8(%rsp)		/* C */
	movq	112(%rsp), %rax
	movq	%rax, 16(%rsp)		/* D */
	vmovsd	%xmm0, 24(%rsp)		/* alpha */
	vmovsd	%xmm1, 32(%rsp)		/* beta */

	/* ======================================================
	 *  Phase 1:  tmp = alpha * (A * B)
	 * ====================================================== */
	vbroadcastsd	24(%rsp), %ymm7		/* alpha in all lanes */

	xorq	%r11, %r11			/* i = 0 */
	.p2align 4
.Lp1_i:
	cmpq	%r12, %r11
	jge	.Lp1_end

	movq	%r11, %rdi
	imulq	%r14, %rdi
	leaq	(%rbp,%rdi,8), %rdi		/* aPtr = &A[i][0] */

	movq	%r11, %r8
	imulq	%r13, %r8
	leaq	(%rbx,%r8,8), %r8		/* tPtr = &tmp[i][0] */

	movq	0(%rsp), %r9			/* B */
	movq	%r13, %rax
	andq	$-4, %rax			/* nj0 = nj & ~3 */

	/* tmp[i][] = 0.0 */
	vxorpd	%ymm2, %ymm2, %ymm2
	xorq	%rcx, %rcx
	testq	%rax, %rax
	jz	.Lp1_ztail
	.p2align 4
.Lp1_zvec:
	vmovupd	%ymm2, (%r8,%rcx,8)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lp1_zvec
.Lp1_ztail:
	cmpq	%r13, %rcx
	jge	.Lp1_k
	vmovsd	%xmm2, (%r8,%rcx,8)
	incq	%rcx
	jmp	.Lp1_ztail

	/* tmp[i][:] += (alpha*A[i][k]) * B[k][:] */
	.p2align 4
.Lp1_k:
	xorq	%r10, %r10			/* k = 0 */
	.p2align 4
.Lp1_kloop:
	cmpq	%r14, %r10
	jge	.Lp1_inext

	vbroadcastsd	(%rdi,%r10,8), %ymm0	/* A[i][k] */
	vmulpd	%ymm7, %ymm0, %ymm0		/* alpha * A[i][k] */

	movq	%r10, %rdx
	imulq	%r13, %rdx
	leaq	(%r9,%rdx,8), %rdx		/* bPtr = &B[k][0] */

	xorq	%rcx, %rcx
	testq	%rax, %rax
	jz	.Lp1_atail
	.p2align 4
.Lp1_avec:
	vmovupd	(%rdx,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r8,%rcx,8), %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%rcx,8)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lp1_avec
.Lp1_atail:
	cmpq	%r13, %rcx
	jge	.Lp1_knext
	vmovsd	(%rdx,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r8,%rcx,8), %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rcx,8)
	incq	%rcx
	jmp	.Lp1_atail
.Lp1_knext:
	incq	%r10
	jmp	.Lp1_kloop

.Lp1_inext:
	incq	%r11
	jmp	.Lp1_i
.Lp1_end:

	/* ======================================================
	 *  Phase 2:  D = beta * D + tmp * C
	 * ====================================================== */
	vbroadcastsd	32(%rsp), %ymm7		/* beta in all lanes */

	xorq	%r11, %r11			/* i = 0 */
	.p2align 4
.Lp2_i:
	cmpq	%r12, %r11
	jge	.Lp2_end

	movq	%r11, %rdi
	imulq	%r15, %rdi
	movq	16(%rsp), %rsi
	leaq	(%rsi,%rdi,8), %rdi		/* dPtr = &D[i][0] */

	movq	%r11, %r8
	imulq	%r13, %r8
	leaq	(%rbx,%r8,8), %r8		/* tPtr = &tmp[i][0] */

	movq	8(%rsp), %r9			/* C */
	movq	%r15, %rax
	andq	$-4, %rax			/* nl0 = nl & ~3 */

	/* D[i][] *= beta */
	xorq	%rcx, %rcx
	testq	%rax, %rax
	jz	.Lp2_btail
	.p2align 4
.Lp2_bvec:
	vmovupd	(%rdi,%rcx,8), %ymm0
	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi,%rcx,8)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lp2_bvec
.Lp2_btail:
	cmpq	%r15, %rcx
	jge	.Lp2_j
	vmovsd	(%rdi,%rcx,8), %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rcx,8)
	incq	%rcx
	jmp	.Lp2_btail

	/* D[i][:] += tmp[i][j] * C[j][:] */
	.p2align 4
.Lp2_j:
	xorq	%r10, %r10			/* j = 0 */
	.p2align 4
.Lp2_jloop:
	cmpq	%r13, %r10
	jge	.Lp2_inext

	vbroadcastsd	(%r8,%r10,8), %ymm0	/* t = tmp[i][j] */

	movq	%r10, %rdx
	imulq	%r15, %rdx
	leaq	(%r9,%rdx,8), %rdx		/* cPtr = &C[j][0] */

	xorq	%rcx, %rcx
	testq	%rax, %rax
	jz	.Lp2_atail
	.p2align 4
.Lp2_avec:
	vmovupd	(%rdx,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdi,%rcx,8), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi,%rcx,8)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lp2_avec
.Lp2_atail:
	cmpq	%r15, %rcx
	jge	.Lp2_jnext
	vmovsd	(%rdx,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdi,%rcx,8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi,%rcx,8)
	incq	%rcx
	jmp	.Lp2_atail
.Lp2_jnext:
	incq	%r10
	jmp	.Lp2_jloop

.Lp2_inext:
	incq	%r11
	jmp	.Lp2_i

.Lp2_end:
	vzeroupper

	/* --- epilogue --- */
	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
