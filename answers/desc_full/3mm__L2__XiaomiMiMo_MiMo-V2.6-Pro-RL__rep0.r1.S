	.file	"mm3.S"

/* ---------------------------------------------------------------------
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G);
 *
 *   G (ni x nl) = (A (ni x nk) * B (nk x nj)) * (C (nj x nm) * D (nm x nl))
 *
 * E (ni x nj) holds the intermediate A*B and F (nj x nl) holds C*D.
 * Both are scratch.  All matrices are packed row-major.
 *
 * Bug fixed: the spill slots for the pointer arguments must lie BELOW the
 * saved callee-saved registers (rbx,r12..r15 are pushed first at rbp-8 ..
 * rbp-40), so the spill area now starts at rbp-48.
 * ------------------------------------------------------------------- */

/* Kernel: Z[nRows x nCols] = X[nRows x nK] * Y[nK x nCols]   (packed row-major)
 *
 * macro arguments
 *   mRows, mK, mCols : loop bounds (register or memory operands)
 *   mpX, mpY, mpZ    : memory operands holding the three base pointers
 *
 * Clobbered: rax,rcx,rdx,rsi,rdi,r8,r9,r10,r11,
 *            xmm2,xmm3,ymm0,ymm1,ymm8,ymm14
 * (i.e. only caller-saved registers)
 */

	.text

.macro matmul mRows, mK, mCols, mpX, mpY, mpZ
	xorq	%rax, %rax			/* i = 0 */
	movq	\mCols, %rcx
	shlq	$3, %rcx			/* rcx = nCols * 8 (row stride of Z/Y) */

.Lmat_i\@:
	cmpq	\mRows, %rax
	jge	.Lmat_out\@

	/* row pointers for this i */
	movq	%rax, %rdx
	imulq	\mCols, %rdx
	shlq	$3, %rdx
	movq	\mpZ, %r10
	addq	%rdx, %r10			/* r10 = &Z[i][0] */

	movq	%rax, %rdx
	imulq	\mK, %rdx
	shlq	$3, %rdx
	movq	\mpX, %r8
	addq	%rdx, %r8			/*  r8 = &X[i][0] */

	movq	\mpY, %r9			/*  r9 = &Y[0][0] */

	/* ---- zero output row Z[i][*] ---- */
	vxorpd	%ymm14, %ymm14, %ymm14
	movq	%r10, %rdi
	movq	\mCols, %rsi
	movq	%rsi, %rdx
	shrq	$3, %rdx
	jz	.Lmat_zt\@

.Lmat_z8\@:
	vmovupd	%ymm14, (%rdi)
	vmovupd	%ymm14, 32(%rdi)
	addq	$64, %rdi
	decq	%rdx
	jnz	.Lmat_z8\@

.Lmat_zt\@:
	movq	%rsi, %rdx
	andq	$7, %rdx
	jz	.Lmat_zd\@

.Lmat_z1\@:
	movq	$0, (%rdi)			/* 0.0 */
	addq	$8, %rdi
	decq	%rdx
	jnz	.Lmat_z1\@

.Lmat_zd\@:
	/* ---- accumulate Z[i][*] += X[i][k] * Y[k][*] ---- */
	xorq	%r11, %r11			/* k = 0 */

.Lmat_k\@:
	cmpq	\mK, %r11
	jge	.Lmat_ni\@

	vbroadcastsd (%r8,%r11,8), %ymm8	/* ymm8 = X[i][k] (all lanes) */

	movq	\mCols, %rsi			/* elements still to do */
	xorq	%rdx, %rdx			/* j = 0 */

.Lmat_j\@:
	cmpq	$8, %rsi
	jb	.Lmat_jt\@

	vmovupd	(%r9,%rdx,8), %ymm0
	vmovupd	32(%r9,%rdx,8), %ymm1
	vmulpd	%ymm8, %ymm0, %ymm0
	vmulpd	%ymm8, %ymm1, %ymm1
	vaddpd	(%r10,%rdx,8), %ymm0, %ymm0
	vaddpd	32(%r10,%rdx,8), %ymm1, %ymm1
	vmovupd	%ymm0, (%r10,%rdx,8)
	vmovupd	%ymm1, 32(%r10,%rdx,8)

	addq	$8, %rdx
	subq	$8, %rsi
	jmp	.Lmat_j\@

.Lmat_jt\@:
	testq	%rsi, %rsi
	jz	.Lmat_kn\@

.Lmat_j1\@:
	vmovsd	(%r9,%rdx,8), %xmm2
	vmulsd	(%r8,%r11,8), %xmm2, %xmm2
	vaddsd	(%r10,%rdx,8), %xmm2, %xmm3
	vmovsd	%xmm3, (%r10,%rdx,8)
	incq	%rdx
	decq	%rsi
	jnz	.Lmat_j1\@

.Lmat_kn\@:
	addq	%rcx, %r9			/* next row of Y */
	incq	%r11
	jmp	.Lmat_k\@

.Lmat_ni\@:
	incq	%rax
	jmp	.Lmat_i\@

.Lmat_out\@:
.endm

	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx			/* rbp-8  */
	pushq	%r12			/* rbp-16 */
	pushq	%r13			/* rbp-24 */
	pushq	%r14			/* rbp-32 */
	pushq	%r15			/* rbp-40 */
	subq	$64, %rsp		/* free space strictly below rbp-40 */

	/* register arguments */
	movq	%rdi, %r12			/* ni */
	movq	%rsi, %r13			/* nj */
	movq	%rdx, %r14			/* nk */
	movq	%rcx, %r15			/* nl */
	movq	%r8,  %rbx			/* nm */

	/* pointer arguments (spill to frame, slots start at rbp-48) */
	movq	%r9, -48(%rbp)			/* E */
	movq	16(%rbp), %rax
	movq	%rax, -56(%rbp)			/* A */
	movq	24(%rbp), %rax
	movq	%rax, -64(%rbp)			/* B */
	movq	32(%rbp), %rax
	movq	%rax, -72(%rbp)			/* F */
	movq	40(%rbp), %rax
	movq	%rax, -80(%rbp)			/* C */
	movq	48(%rbp), %rax
	movq	%rax, -88(%rbp)			/* D */
	movq	56(%rbp), %rax
	movq	%rax, -96(%rbp)			/* G */

	/* E (ni x nj) = A (ni x nk) * B (nk x nj) */
	matmul	%r12, %r14, %r13, -56(%rbp), -64(%rbp), -48(%rbp)

	/* F (nj x nl) = C (nj x nm) * D (nm x nl) */
	matmul	%r13, %rbx, %r15, -80(%rbp), -88(%rbp), -72(%rbp)

	/* G (ni x nl) = E (ni x nj) * F (nj x nl) */
	matmul	%r12, %r13, %r15, -48(%rbp), -72(%rbp), -96(%rbp)

	vzeroupper

	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
