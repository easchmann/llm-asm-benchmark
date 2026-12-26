/* mm3.S - G = (A*B) * (C*D)
 *
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D, double *G)
 *
 *  E = A*B   (ni x nj)  = (ni x nk) * (nk x nj)
 *  F = C*D   (nj x nl)  = (nj x nm) * (nm x nl)
 *  G = E*F   (ni x nl)  = (ni x nj) * (nj x nl)
 *
 *  AVX (no FMA, no AVX-512).
 */

	.text

/* ---------------------------------------------------------------------
 * GEMM macro:  Cm[M x N] = Am[M x K] * Bm[K x N]   (all row-major,
 * leading dimensions K, N, N respectively).
 *
 * Inputs (consumed):
 *   %rdi = M, %rsi = N, %rdx = K, %rcx = Am, %r8 = Bm, %r9 = Cm
 * Clobbers: rax, rbx, rbp, rdi, rsi, rdx, rcx, r8-r15, ymm0-ymm8
 *
 * Loop order i -> j-block -> k, keeping the C block in registers.
 * ------------------------------------------------------------------ */
	.macro	GEMM
	movq	%rsi, %rbp
	shlq	$3, %rbp			/* ldb in bytes = N*8      */
	xorq	%r10, %r10			/* i = 0                   */
.Li_loop\@:
	cmpq	%rdi, %r10
	jge	.Li_done\@

	movq	%r10, %rax
	imulq	%rdx, %rax
	shlq	$3, %rax
	leaq	(%rcx,%rax), %r11		/* Ap0 = Am + i*K          */

	movq	%r10, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	leaq	(%r9,%rax), %rbx		/* Cp  = Cm + i*N          */

	xorq	%r12, %r12			/* j = 0                   */

	/* ---------------- 16 doubles per iteration ---------------- */
	leaq	-16(%rsi), %rax			/* limit = N - 16          */
.Lj16\@:
	cmpq	%rax, %r12
	jg	.Lj16_done\@
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	leaq	(%r8,%r12,8), %r14		/* Bp = Bm + j             */
	movq	%r11, %r15			/* Ap = Ap0                */
	movq	%rdx, %r13			/* k counter = K           */
.Lk16\@:
	vbroadcastsd	(%r15), %ymm4
	vmulpd	(%r14), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%r14), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmulpd	64(%r14), %ymm4, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2
	vmulpd	96(%r14), %ymm4, %ymm8
	vaddpd	%ymm8, %ymm3, %ymm3
	addq	$8, %r15
	addq	%rbp, %r14
	decq	%r13
	jnz	.Lk16\@
	vmovupd	%ymm0, (%rbx,%r12,8)
	vmovupd	%ymm1, 32(%rbx,%r12,8)
	vmovupd	%ymm2, 64(%rbx,%r12,8)
	vmovupd	%ymm3, 96(%rbx,%r12,8)
	addq	$16, %r12
	jmp	.Lj16\@
.Lj16_done\@:

	/* ---------------- 4 doubles per iteration ----------------- */
	leaq	-4(%rsi), %rax			/* limit = N - 4           */
.Lj4\@:
	cmpq	%rax, %r12
	jg	.Lj4_done\@
	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r8,%r12,8), %r14
	movq	%r11, %r15
	movq	%rdx, %r13
.Lk4\@:
	vbroadcastsd	(%r15), %ymm4
	vmulpd	(%r14), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$8, %r15
	addq	%rbp, %r14
	decq	%r13
	jnz	.Lk4\@
	vmovupd	%ymm0, (%rbx,%r12,8)
	addq	$4, %r12
	jmp	.Lj4\@
.Lj4_done\@:

	/* ---------------- scalar tail ----------------------------- */
.Lj1\@:
	cmpq	%rsi, %r12
	jge	.Lj1_done\@
	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r8,%r12,8), %r14
	movq	%r11, %r15
	movq	%rdx, %r13
.Lk1\@:
	vmovsd	(%r15), %xmm4
	vmulsd	(%r14), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	addq	$8, %r15
	addq	%rbp, %r14
	decq	%r13
	jnz	.Lk1\@
	vmovsd	%xmm0, (%rbx,%r12,8)
	incq	%r12
	jmp	.Lj1\@
.Lj1_done\@:

	incq	%r10
	jmp	.Li_loop\@
.Li_done\@:
	.endm

/* ------------------------------------------------------------------ */
	.globl	mm3
	.type	mm3, @function
	.align	16
mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$120, %rsp

	/* local frame layout:
	 *   0: ni   8: nj  16: nk  24: nl  32: nm  40: E
	 *  48: A   56: B   64: F   72: C   80: D   88: G
	 * incoming stack args are at 176..216(%rsp) */
	movq	%rdi, 0(%rsp)
	movq	%rsi, 8(%rsp)
	movq	%rdx, 16(%rsp)
	movq	%rcx, 24(%rsp)
	movq	%r8, 32(%rsp)
	movq	%r9, 40(%rsp)

	movq	176(%rsp), %rax			/* A */
	movq	%rax, 48(%rsp)
	movq	184(%rsp), %rax			/* B */
	movq	%rax, 56(%rsp)
	movq	192(%rsp), %rax			/* F */
	movq	%rax, 64(%rsp)
	movq	200(%rsp), %rax			/* C */
	movq	%rax, 72(%rsp)
	movq	208(%rsp), %rax			/* D */
	movq	%rax, 80(%rsp)
	movq	216(%rsp), %rax			/* G */
	movq	%rax, 88(%rsp)

	/* ---- E = A * B      (ni x nj) = (ni x nk)*(nk x nj) ---- */
	movq	0(%rsp), %rdi			/* M = ni */
	movq	8(%rsp), %rsi			/* N = nj */
	movq	16(%rsp), %rdx			/* K = nk */
	movq	48(%rsp), %rcx			/* A      */
	movq	56(%rsp), %r8			/* B      */
	movq	40(%rsp), %r9			/* E      */
	GEMM

	/* ---- F = C * D      (nj x nl) = (nj x nm)*(nm x nl) ---- */
	movq	8(%rsp), %rdi			/* M = nj */
	movq	24(%rsp), %rsi			/* N = nl */
	movq	32(%rsp), %rdx			/* K = nm */
	movq	72(%rsp), %rcx			/* C      */
	movq	80(%rsp), %r8			/* D      */
	movq	64(%rsp), %r9			/* F      */
	GEMM

	/* ---- G = E * F      (ni x nl) = (ni x nj)*(nj x nl) ---- */
	movq	0(%rsp), %rdi			/* M = ni */
	movq	24(%rsp), %rsi			/* N = nl */
	movq	8(%rsp), %rdx			/* K = nj */
	movq	40(%rsp), %rcx			/* E      */
	movq	64(%rsp), %r8			/* F      */
	movq	88(%rsp), %r9			/* G      */
	GEMM

	vzeroupper
	addq	$120, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
