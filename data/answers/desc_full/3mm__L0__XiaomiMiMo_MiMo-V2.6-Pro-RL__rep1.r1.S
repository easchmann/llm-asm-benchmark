/* mm3:  E = A*B ;  F = C*D ;  G = E*F
 *
 *   A : ni x nk          B : nk x nj        E : ni x nj
 *   C : nj x nm          D : nm x nl        F : nj x nl
 *   E : ni x nj          F : nj x nl        G : ni x nl
 *
 * All matrices live in row-major order: element (i, j) of a matrix with
 * c columns is at index i*c + j.
 *
 * Implementation notes
 * --------------------
 * Only the baseline x86-64 instruction set is used (SSE2), so the code
 * runs on every x86-64 machine.
 *
 * A single generic kernel computes  Z(R x C) = X(R x K) * Y(K x C)
 * with 4x4 output tiles.  Each output element is accumulated as
 *
 *      acc = 0.0;
 *      for (k = 0; k < K; k++) acc += X[i][k] * Y[k][j];
 *
 * i.e. the products and additions are performed in exactly the same order
 * as in the reference implementation and only one rounding per operation
 * is applied (no FMA, no re-association), hence the results of every
 * element are bit-identical to the C reference code.
 *
 * System V AMD64 ABI (rdi, rsi, rdx, rcx, r8, r9 + stack).
 */

	.text

/* ------------------------------------------------------------------
 * mmkernel :  Z(R x C) = X(R x K) * Y(K x C)
 *
 * in  :  r12 = R     (rows of X and Z)
 *        r13 = C     (cols of Y and Z)
 *        r14 = K     (reduction length)
 *        r15 = X     (R x K)
 *        rbx = Y     (K x C)
 *        rbp = Z     (R x C, output)
 *
 * out :  Z written; clobbers rax rcx rdx rsi rdi r8 r9 r10 r11 xmm0-15.
 * ------------------------------------------------------------------ */
	.macro mmkernel

	leaq	(,%r13,8), %r10			/* r10 = 8*C : row stride of Y and Z */

	/* --------------- 4 x 4 tiles ---------------- */
	xorl	%edi, %edi			/* i0 = 0 */
.Li\@:
	leaq	4(%rdi), %rax
	cmpq	%r12, %rax
	ja	.Liend\@			/* fewer than 4 rows left */

	xorl	%ecx, %ecx			/* j0 = 0 */
.Lj\@:
	leaq	4(%rcx), %rax
	cmpq	%r13, %rax
	ja	.Ljend\@			/* fewer than 4 columns left */

	/* pointers for this tile */
	leaq	(,%r14,8), %r11			/* r11 = 8*K : row stride of X */
	imulq	%r11, %rdi, %rsi
	addq	%r15, %rsi			/* rsi = &X[i0+0][0] */
	leaq	(%rsi,%r11), %rdx		/* rdx = &X[i0+1][0] */
	leaq	(%rdx,%r11), %r8		/* r8  = &X[i0+2][0] */
	leaq	(%r8,%r11), %r9			/* r9  = &X[i0+3][0] */
	leaq	(%rsi,%r11), %r11		/* r11 = end of the row of X */
	leaq	(%rbx,%rcx,8), %rax		/* rax = &Y[0][j0] */

	pxor	%xmm0, %xmm0
	pxor	%xmm1, %xmm1
	pxor	%xmm2, %xmm2
	pxor	%xmm3, %xmm3
	pxor	%xmm4, %xmm4
	pxor	%xmm5, %xmm5
	pxor	%xmm6, %xmm6
	pxor	%xmm7, %xmm7

.Lk\@:
	movupd	(%rax), %xmm10			/* Y[k][j0 .. j0+1] */
	movupd	16(%rax), %xmm11		/* Y[k][j0+2 .. j0+3] */
	addq	%r10, %rax			/* next row of Y */

	/* row i0+0 */
	movsd	(%rsi), %xmm8
	addq	$8, %rsi
	unpcklpd %xmm8, %xmm8			/* X[i0+0][k] duplicated */
	movapd	%xmm8, %xmm9
	mulpd	%xmm10, %xmm8
	mulpd	%xmm11, %xmm9
	addpd	%xmm8, %xmm0
	addpd	%xmm9, %xmm1

	/* row i0+1 */
	movsd	(%rdx), %xmm8
	addq	$8, %rdx
	unpcklpd %xmm8, %xmm8
	movapd	%xmm8, %xmm9
	mulpd	%xmm10, %xmm8
	mulpd	%xmm11, %xmm9
	addpd	%xmm8, %xmm2
	addpd	%xmm9, %xmm3

	/* row i0+2 */
	movsd	(%r8), %xmm8
	addq	$8, %r8
	unpcklpd %xmm8, %xmm8
	movapd	%xmm8, %xmm9
	mulpd	%xmm10, %xmm8
	mulpd	%xmm11, %xmm9
	addpd	%xmm8, %xmm4
	addpd	%xmm9, %xmm5

	/* row i0+3 */
	movsd	(%r9), %xmm8
	addq	$8, %r9
	unpcklpd %xmm8, %xmm8
	movapd	%xmm8, %xmm9
	mulpd	%xmm10, %xmm8
	mulpd	%xmm11, %xmm9
	addpd	%xmm8, %xmm6
	addpd	%xmm9, %xmm7

	cmpq	%r11, %rsi
	jb	.Lk\@

	/* store the 4x4 tile */
	imulq	%r10, %rdi, %rax
	addq	%rbp, %rax
	leaq	(%rax,%rcx,8), %rax		/* &Z[i0][j0] */
	movupd	%xmm0, (%rax)
	movupd	%xmm1, 16(%rax)
	addq	%r10, %rax
	movupd	%xmm2, (%rax)
	movupd	%xmm3, 16(%rax)
	addq	%r10, %rax
	movupd	%xmm4, (%rax)
	movupd	%xmm5, 16(%rax)
	addq	%r10, %rax
	movupd	%xmm6, (%rax)
	movupd	%xmm7, 16(%rax)

	addq	$4, %rcx
	jmp	.Lj\@
.Ljend\@:
	addq	$4, %rdi
	jmp	.Li\@
.Liend\@:

	/* ------------- tail rows: i >= R & ~3, all columns ------------- */
	movq	%r12, %rdi
	andq	$-4, %rdi			/* rdi = R & ~3 */
.Lr\@:
	cmpq	%r12, %rdi
	jae	.Lrend\@

	leaq	(,%r14,8), %r11
	imulq	%r11, %rdi, %rsi
	addq	%r15, %rsi			/* rsi = &X[i][0] */
	imulq	%r10, %rdi, %r9
	addq	%rbp, %r9			/* r9  = &Z[i][0] */

	xorl	%ecx, %ecx			/* j = 0 */
.Lrj\@:
	cmpq	%r13, %rcx
	jae	.Lrjend\@

	pxor	%xmm0, %xmm0
	movq	%rsi, %rdx			/* p = &X[i][0] */
	leaq	(%rbx,%rcx,8), %rax		/* q = &Y[0][j] */
	movq	%r14, %r8			/* k counter */
.Lrk\@:
	movsd	(%rdx), %xmm1
	mulsd	(%rax), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rdx
	addq	%r10, %rax
	decq	%r8
	jnz	.Lrk\@

	movsd	%xmm0, (%r9,%rcx,8)
	incq	%rcx
	jmp	.Lrj\@
.Lrjend\@:
	incq	%rdi
	jmp	.Lr\@
.Lrend\@:

	/* ------------- tail columns: j >= C & ~3, i < R & ~3 ------------- */
	movq	%r12, %r11
	andq	$-4, %r11			/* r11 = R & ~3 */
	movq	%r13, %rcx
	andq	$-4, %rcx			/* rcx = C & ~3 */
.Lc\@:
	cmpq	%r13, %rcx
	jae	.Lcend\@

	xorl	%edi, %edi			/* i = 0 */
.Lci\@:
	cmpq	%r11, %rdi
	jae	.Lciend\@

	leaq	(,%r14,8), %rax
	imulq	%rax, %rdi, %rdx
	addq	%r15, %rdx			/* rdx = &X[i][0] */
	leaq	(%rbx,%rcx,8), %rax		/* rax = &Y[0][j] */

	pxor	%xmm0, %xmm0
	movq	%r14, %r8			/* k counter */
.Lck\@:
	movsd	(%rdx), %xmm1
	mulsd	(%rax), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rdx
	addq	%r10, %rax
	decq	%r8
	jnz	.Lck\@

	imulq	%r10, %rdi, %rax
	addq	%rbp, %rax
	movsd	%xmm0, (%rax,%rcx,8)

	incq	%rdi
	jmp	.Lci\@
.Lciend\@:
	incq	%rcx
	jmp	.Lc\@
.Lcend\@:

	.endm


	.p2align 4
	.globl mm3
	.type mm3, @function
mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$128, %rsp

	/* incoming: rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
	 *           stack: A B F C D G   (at 184/192/200/208/216/224)
	 */
	movq	%rdi,   0(%rsp)			/* ni */
	movq	%rsi,   8(%rsp)			/* nj */
	movq	%rdx,  16(%rsp)			/* nk */
	movq	%rcx,  24(%rsp)			/* nl */
	movq	%r8,   32(%rsp)			/* nm */
	movq	%r9,   40(%rsp)			/* E  */
	movq	184(%rsp), %rax
	movq	%rax,  48(%rsp)			/* A  */
	movq	192(%rsp), %rax
	movq	%rax,  56(%rsp)			/* B  */
	movq	200(%rsp), %rax
	movq	%rax,  64(%rsp)			/* F  */
	movq	208(%rsp), %rax
	movq	%rax,  72(%rsp)			/* C  */
	movq	216(%rsp), %rax
	movq	%rax,  80(%rsp)			/* D  */
	movq	224(%rsp), %rax
	movq	%rax,  88(%rsp)			/* G  */

	/* ---------------------- E = A * B ---------------------- */
	movq	 0(%rsp), %r12			/* R = ni */
	movq	 8(%rsp), %r13			/* C = nj */
	movq	16(%rsp), %r14			/* K = nk */
	movq	48(%rsp), %r15			/* X = A */
	movq	56(%rsp), %rbx			/* Y = B */
	movq	40(%rsp), %rbp			/* Z = E */
	mmkernel

	/* ---------------------- F = C * D ---------------------- */
	movq	 8(%rsp), %r12			/* R = nj */
	movq	24(%rsp), %r13			/* C = nl */
	movq	32(%rsp), %r14			/* K = nm */
	movq	72(%rsp), %r15			/* X = C */
	movq	80(%rsp), %rbx			/* Y = D */
	movq	64(%rsp), %rbp			/* Z = F */
	mmkernel

	/* ---------------------- G = E * F ---------------------- */
	movq	 0(%rsp), %r12			/* R = ni */
	movq	24(%rsp), %r13			/* C = nl */
	movq	 8(%rsp), %r14			/* K = nj */
	movq	40(%rsp), %r15			/* X = E */
	movq	64(%rsp), %rbx			/* Y = F */
	movq	88(%rsp), %rbp			/* Z = G */
	mmkernel

	addq	$128, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size mm3, .-mm3

	.section .note.GNU-stack,"",@progbits
