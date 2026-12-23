/*
 * mm3.S -- x86-64 (System V AMD64 ABI) implementation of
 *
 *   void mm3(long ni, long nj, long nk, long nl, long nm,
 *            double *E, const double *A, const double *B,
 *            double *F, const double *C, const double *D,
 *            double *G);
 *
 * All matrices are row major:
 *   A : ni x nk        B : nk x nj      E : ni x nj (out, also scratch)
 *   C : nj x nm        D : nm x nl      F : nj x nl (out, also scratch)
 *   E : ni x nj        F : nj x nl      G : ni x nl (out)
 *
 * Three products are computed:
 *   E = A * B,  F = C * D,  G = E * F
 *
 * Every product is  X(p x q) = P(p x t) * Q(t x q)  and the same
 * register-blocked / SIMD micro kernel is used for all of them (the
 * code for the kernels is emitted once per product through macros).
 *
 * Instructions used: SSE2 / AVX / AVX2 only (no AVX-512, no FMA, so the
 * accumulation order and the rounding exactly match the C reference).
 * No function is ever called.
 *
 * Register contract of the micro kernels (all sizes are in bytes):
 *   rsi  -> P[i][0]        first row of the current row block
 *   r15   = P row stride   (8*t)
 *   r13  -> base of Q
 *   rbp   = Q and X row stride (8*q)      (both have q columns)
 *   r9    = byte offset of the current column group inside a row
 *   rdi  -> X[i][0]        first output row
 *   rdx  -> X[i+1][0]      second output row (only for 2 row blocks)
 *   r14   = t              k trip count (always >= 1)
 * Scratch (caller saved): rax, rcx, r10 and xmm/ymm 0..9.
 */

	.file	"mm3.S"
	.text

/* --------------------------------------------------------------------
 *  8 column group (4+4 doubles), `ra` rows (1 or 2)
 * -------------------------------------------------------------------- */
	.macro	K8	ra
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	.if \ra == 2
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	.endif
	movq	%rsi, %r10
	leaq	(%r13,%r9), %rcx
	movq	%r14, %rax
.Lk8\@:
	vbroadcastsd	(%r10), %ymm4
	.if \ra == 2
	vbroadcastsd	(%r10,%r15), %ymm5
	.endif
	vmovupd	(%rcx), %ymm6
	vmovupd	32(%rcx), %ymm7
	vmulpd	%ymm4, %ymm6, %ymm8
	vmulpd	%ymm4, %ymm7, %ymm9
	vaddpd	%ymm8, %ymm0, %ymm0
	vaddpd	%ymm9, %ymm1, %ymm1
	.if \ra == 2
	vmulpd	%ymm5, %ymm6, %ymm8
	vmulpd	%ymm5, %ymm7, %ymm9
	vaddpd	%ymm8, %ymm2, %ymm2
	vaddpd	%ymm9, %ymm3, %ymm3
	.endif
	addq	$8, %r10
	addq	%rbp, %rcx
	decq	%rax
	jnz	.Lk8\@
	vmovupd	%ymm0, (%rdi,%r9)
	vmovupd	%ymm1, 32(%rdi,%r9)
	.if \ra == 2
	vmovupd	%ymm2, (%rdx,%r9)
	vmovupd	%ymm3, 32(%rdx,%r9)
	.endif
	.endm

/* --------------------------------------------------------------------
 *  4 column group
 * -------------------------------------------------------------------- */
	.macro	K4	ra
	vxorpd	%ymm0, %ymm0, %ymm0
	.if \ra == 2
	vxorpd	%ymm1, %ymm1, %ymm1
	.endif
	movq	%rsi, %r10
	leaq	(%r13,%r9), %rcx
	movq	%r14, %rax
.Lk4\@:
	vbroadcastsd	(%r10), %ymm2
	.if \ra == 2
	vbroadcastsd	(%r10,%r15), %ymm3
	.endif
	vmovupd	(%rcx), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	.if \ra == 2
	vmulpd	%ymm3, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	.endif
	addq	$8, %r10
	addq	%rbp, %rcx
	decq	%rax
	jnz	.Lk4\@
	vmovupd	%ymm0, (%rdi,%r9)
	.if \ra == 2
	vmovupd	%ymm1, (%rdx,%r9)
	.endif
	.endm

/* --------------------------------------------------------------------
 *  2 column group
 * -------------------------------------------------------------------- */
	.macro	K2	ra
	vxorpd	%xmm0, %xmm0, %xmm0
	.if \ra == 2
	vxorpd	%xmm1, %xmm1, %xmm1
	.endif
	movq	%rsi, %r10
	leaq	(%r13,%r9), %rcx
	movq	%r14, %rax
.Lk2\@:
	vmovddup	(%r10), %xmm2
	.if \ra == 2
	vmovddup	(%r10,%r15), %xmm3
	.endif
	vmovupd	(%rcx), %xmm4
	vmulpd	%xmm2, %xmm4, %xmm5
	vaddpd	%xmm5, %xmm0, %xmm0
	.if \ra == 2
	vmulpd	%xmm3, %xmm4, %xmm5
	vaddpd	%xmm5, %xmm1, %xmm1
	.endif
	addq	$8, %r10
	addq	%rbp, %rcx
	decq	%rax
	jnz	.Lk2\@
	vmovupd	%xmm0, (%rdi,%r9)
	.if \ra == 2
	vmovupd	%xmm1, (%rdx,%r9)
	.endif
	.endm

/* --------------------------------------------------------------------
 *  1 column
 * -------------------------------------------------------------------- */
	.macro	K1	ra
	vxorpd	%xmm0, %xmm0, %xmm0
	.if \ra == 2
	vxorpd	%xmm1, %xmm1, %xmm1
	.endif
	movq	%rsi, %r10
	leaq	(%r13,%r9), %rcx
	movq	%r14, %rax
.Lk1\@:
	vmovsd	(%r10), %xmm2
	.if \ra == 2
	vmovsd	(%r10,%r15), %xmm3
	.endif
	vmovsd	(%rcx), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	.if \ra == 2
	vmulsd	%xmm3, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1
	.endif
	addq	$8, %r10
	addq	%rbp, %rcx
	decq	%rax
	jnz	.Lk1\@
	vmovsd	%xmm0, (%rdi,%r9)
	.if \ra == 2
	vmovsd	%xmm1, (%rdx,%r9)
	.endif
	.endm

/* --------------------------------------------------------------------
 *  column loop for one row block of `ra` rows
 *  rax/rcx/r9 are scratch, the k trip count is never changed
 * -------------------------------------------------------------------- */
	.macro	COLLOOP	ra
	xorl	%r9d, %r9d
.Lcol\@:
	movq	%rbp, %rax
	subq	%r9, %rax		/* bytes left in the row */
	cmpq	$64, %rax
	jb	.Lc4\@
	K8	\ra
	addq	$64, %r9
	jmp	.Lcol\@
.Lc4\@:
	cmpq	$32, %rax
	jb	.Lc2\@
	K4	\ra
	addq	$32, %r9
	movq	%rbp, %rax
	subq	%r9, %rax
.Lc2\@:
	cmpq	$16, %rax
	jb	.Lc1\@
	K2	\ra
	addq	$16, %r9
	movq	%rbp, %rax
	subq	%r9, %rax
.Lc1\@:
	cmpq	$8, %rax
	jb	.Lcend\@
	K1	\ra
.Lcend\@:
	.endm

/* ==================================================================== */
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$240, %rsp

	/*
	 * frame layout (rsp = current rsp)
	 *  0.. 32 : ni, nj, nk, nl, nm
	 * 40.. 88 : E, A, B, F, C, D, G
	 * 96..239: three descriptors {p, t, q, P, Q, X}
	 *
	 * incoming stack arguments are at
	 * 288(A) 296(B) 304(F) 312(C) 320(D) 328(G)   (5 pushes + 240 + 8)
	 */
	movq	%rdi,   0(%rsp)		/* ni */
	movq	%rsi,   8(%rsp)		/* nj */
	movq	%rdx,  16(%rsp)		/* nk */
	movq	%rcx,  24(%rsp)		/* nl */
	movq	%r8,   32(%rsp)		/* nm */
	movq	%r9,   40(%rsp)		/* E  */
	movq	288(%rsp), %rax
	movq	%rax,  48(%rsp)		/* A  */
	movq	296(%rsp), %rax
	movq	%rax,  56(%rsp)		/* B  */
	movq	304(%rsp), %rax
	movq	%rax,  64(%rsp)		/* F  */
	movq	312(%rsp), %rax
	movq	%rax,  72(%rsp)		/* C  */
	movq	320(%rsp), %rax
	movq	%rax,  80(%rsp)		/* D  */
	movq	328(%rsp), %rax
	movq	%rax,  88(%rsp)		/* G  */

	/* descriptor 0 :  E = A * B ; p = ni, t = nk, q = nj */
	movq	 0(%rsp), %rax
	movq	%rax,  96(%rsp)		/* p = ni */
	movq	16(%rsp), %rax
	movq	%rax, 104(%rsp)		/* t = nk */
	movq	 8(%rsp), %rax
	movq	%rax, 112(%rsp)		/* q = nj */
	movq	48(%rsp), %rax
	movq	%rax, 120(%rsp)		/* P = A */
	movq	56(%rsp), %rax
	movq	%rax, 128(%rsp)		/* Q = B */
	movq	40(%rsp), %rax
	movq	%rax, 136(%rsp)		/* X = E */

	/* descriptor 1 :  F = C * D ; p = nj, t = nm, q = nl */
	movq	 8(%rsp), %rax
	movq	%rax, 144(%rsp)		/* p = nj */
	movq	32(%rsp), %rax
	movq	%rax, 152(%rsp)		/* t = nm */
	movq	24(%rsp), %rax
	movq	%rax, 160(%rsp)		/* q = nl */
	movq	72(%rsp), %rax
	movq	%rax, 168(%rsp)		/* P = C */
	movq	80(%rsp), %rax
	movq	%rax, 176(%rsp)		/* Q = D */
	movq	64(%rsp), %rax
	movq	%rax, 184(%rsp)		/* X = F */

	/* descriptor 2 :  G = E * F ; p = ni, t = nj, q = nl */
	movq	 0(%rsp), %rax
	movq	%rax, 192(%rsp)		/* p = ni */
	movq	 8(%rsp), %rax
	movq	%rax, 200(%rsp)		/* t = nj */
	movq	24(%rsp), %rax
	movq	%rax, 208(%rsp)		/* q = nl */
	movq	40(%rsp), %rax
	movq	%rax, 216(%rsp)		/* P = E */
	movq	64(%rsp), %rax
	movq	%rax, 224(%rsp)		/* Q = F */
	movq	88(%rsp), %rax
	movq	%rax, 232(%rsp)		/* X = G */

	/* ------------------ main loop over the three products -------- */
	leaq	96(%rsp), %r11		/* current descriptor */
	movl	$3, %r8d		/* three products */

.Lphase:
	movq	 0(%r11), %r12		/* p = number of rows           */
	movq	 8(%r11), %r14		/* t = inner dimension          */
	movq	16(%r11), %rax		/* q = number of columns        */
	movq	%r14, %r15
	shlq	$3, %r15		/* P row stride  = 8*t          */
	movq	%rax, %rbp
	shlq	$3, %rbp		/* Q/X row stride = 8*q         */
	movq	24(%r11), %rsi		/* P base                       */
	movq	32(%r11), %r13		/* Q base                       */
	movq	40(%r11), %rdi		/* X base (row pointer)         */

.Lrow:
	testq	%r12, %r12
	jz	.Lpdone
	cmpq	$2, %r12
	jb	.Lrow1

	/* two rows at a time (keeps Q in cache for 2 rows) */
	leaq	(%rdi,%rbp), %rdx	/* second output row            */
	COLLOOP	2
	leaq	(%rsi,%r15,2), %rsi
	leaq	(%rdi,%rbp,2), %rdi
	subq	$2, %r12
	jmp	.Lrow

.Lrow1:
	COLLOOP	1
.Lpdone:
	addq	$48, %r11
	decq	%r8
	jnz	.Lphase

	/* ------------------ epilogue -------------------------------- */
	addq	$240, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
