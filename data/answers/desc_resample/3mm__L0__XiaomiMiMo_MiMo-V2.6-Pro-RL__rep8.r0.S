/*
 * File: mm3.S
 *
 *   void mm3(long ni, long nj, long nk, long nl, long nm,
 *            double *E, const double *A, const double *B,
 *            double *F, const double *C, const double *D,
 *            double *G);
 *
 *   E = A (ni x nk) * B (nk x nj)
 *   F = C (nj x nm) * D (nm x nl)
 *   G = E (ni x nj) * F (nj x nl)        (G is written only)
 *
 * All matrices are row major: element (i,j) of a matrix with c columns
 * is at base + (i*c + j)*8.  E and F are scratch and end up with
 * meaningless contents.  No two arrays overlap.
 *
 * Strategy
 * --------
 * Written once as a GNU assembler macro, the generic product
 *
 *      CREG (M x N) = AREG (M x K) * BREG (K x N)
 *
 * is expanded three times, once per product.  For every group of 32
 * (or 8) columns of CREG the vector dimension is the columns and the
 * innermost loop reduces over k, so the summation order over k is
 * exactly the order of the reference C code and the results are bit
 * identical.  Columns that cannot fill a whole register are finished
 * with scalar code.  Only SSE2/AVX/AVX2 are used (no AVX-512) and the
 * function never calls anything else.
 */

/* ============================================================
 * GEMM MREG, NREG, KREG, AREG, BREG, CREG
 *
 *   Computes CREG[i*NREG+j] = sum_k AREG[i*KREG+k] * BREG[k*NREG+j]
 *   for 0 <= i < MREG, 0 <= j < NREG (row major, doubles).
 *
 *   The six operands are register names and are preserved.
 *   Scratch: rax, rbx, rcx, r10..r15 and all vector registers.
 * ============================================================ */
	.macro	GEMM	MREG, NREG, KREG, AREG, BREG, CREG

	leaq	(,\NREG,8), %r10	/* 8*N : row stride of B and CREG */
	leaq	(,\KREG,8), %r11	/* 8*K : row stride of A          */
	xorl	%r15d, %r15d		/* jb = 0 : first column of block */

/* ---- blocks of 32 columns --------------------------------- */
.Ljb\@:
	movq	\NREG, %rax
	subq	%r15, %rax		/* columns still to do */
	cmpq	$32, %rax
	jl	.Ljb8\@

	leaq	(\BREG, %r15, 8), %r14	/* r14 = &B[0][jb]     */
	xorl	%ebx, %ebx		/* i = 0               */
	movq	\AREG, %r12		/* r12 = &A[i][0]      */
	movq	\CREG, %r13		/* r13 = &CREG[i][0]   */

	.p2align	4
.Lrow32\@:
	cmpq	\MREG, %rbx
	jge	.Lrow32e\@

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%eax, %eax		/* k = 0               */
	movq	%r14, %rcx		/* rcx = &B[k][jb]     */

	.p2align	4
.Lk32\@:
	cmpq	\KREG, %rax
	jge	.Lk32e\@

	vbroadcastsd	(%r12,%rax,8), %ymm4
	vmovupd	(%rcx), %ymm5
	vmovupd	32(%rcx), %ymm6
	vmovupd	64(%rcx), %ymm7
	vmovupd	96(%rcx), %ymm8
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm6, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmulpd	%ymm7, %ymm4, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2
	vmulpd	%ymm8, %ymm4, %ymm8
	vaddpd	%ymm8, %ymm3, %ymm3

	addq	%r10, %rcx		/* next row of B  */
	addq	$1, %rax		/* ++k            */
	jmp	.Lk32\@

.Lk32e\@:
	vmovupd	%ymm0,    (%r13,%r15,8)
	vmovupd	%ymm1,  32(%r13,%r15,8)
	vmovupd	%ymm2,  64(%r13,%r15,8)
	vmovupd	%ymm3,  96(%r13,%r15,8)

	addq	%r11, %r12		/* next row of A     */
	addq	%r10, %r13		/* next row of CREG  */
	addq	$1, %rbx		/* ++i               */
	jmp	.Lrow32\@

.Lrow32e\@:
	addq	$32, %r15		/* jb += 32          */
	jmp	.Ljb\@

/* ---- blocks of 8 columns ---------------------------------- */
.Ljb8\@:
	cmpq	$8, %rax
	jl	.Ljb1\@

	leaq	(\BREG, %r15, 8), %r14
	xorl	%ebx, %ebx
	movq	\AREG, %r12
	movq	\CREG, %r13

	.p2align	4
.Lrow8\@:
	cmpq	\MREG, %rbx
	jge	.Lrow8e\@

	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
	movq	%r14, %rcx

	.p2align	4
.Lk8\@:
	cmpq	\KREG, %rax
	jge	.Lk8e\@

	vbroadcastsd	(%r12,%rax,8), %ymm4
	vmovupd	(%rcx), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	addq	%r10, %rcx
	addq	$1, %rax
	jmp	.Lk8\@

.Lk8e\@:
	vmovupd	%ymm0, (%r13,%r15,8)

	addq	%r11, %r12
	addq	%r10, %r13
	addq	$1, %rbx
	jmp	.Lrow8\@

.Lrow8e\@:
	addq	$8, %r15
	jmp	.Ljb\@

/* ---- leftover columns, one at a time ----------------------- */
.Ljb1\@:
	cmpq	\NREG, %r15
	jae	.Lgemmend\@

	xorl	%ebx, %ebx		/* i = 0             */
	movq	\AREG, %r12
	movq	\CREG, %r13

	.p2align	4
.Lrow1\@:
	cmpq	\MREG, %rbx
	jge	.Lrow1e\@

	leaq	(\BREG, %r15, 8), %rcx	/* rcx = &B[0][jb]   */
	movq	%r12, %rax		/* rax = &A[i][0]    */
	leaq	(%r12,%r11), %r14	/* r14 = end of row  */
	vxorpd	%xmm0, %xmm0, %xmm0

	.p2align	4
.Lk1\@:
	cmpq	%r14, %rax
	jae	.Lk1e\@

	vmovsd	(%rax), %xmm1
	vmovsd	(%rcx), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	addq	$8, %rax
	addq	%r10, %rcx
	jmp	.Lk1\@

.Lk1e\@:
	vmovsd	%xmm0, (%r13,%r15,8)

	addq	%r11, %r12
	addq	%r10, %r13
	addq	$1, %rbx
	jmp	.Lrow1\@

.Lrow1e\@:
	addq	$1, %r15
	jmp	.Ljb1\@

.Lgemmend\@:
	.endm

/* ============================================================
 * mm3
 * ============================================================ */
	.text
	.globl	mm3
	.type	mm3, @function
	.p2align	4
mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$104, %rsp		/* local frame + stack alignment */

	/* copy the whole argument set into the local frame
	   (the six stack arguments live at 160(%rsp)..200(%rsp)) */
	movq	%rdi,   0(%rsp)		/* ni  */
	movq	%rsi,   8(%rsp)		/* nj  */
	movq	%rdx,  16(%rsp)		/* nk  */
	movq	%rcx,  24(%rsp)		/* nl  */
	movq	%r8,   32(%rsp)		/* nm  */
	movq	%r9,   40(%rsp)		/* E   */
	movq	160(%rsp), %rax
	movq	%rax,  48(%rsp)		/* A   */
	movq	168(%rsp), %rax
	movq	%rax,  56(%rsp)		/* B   */
	movq	176(%rsp), %rax
	movq	%rax,  64(%rsp)		/* F   */
	movq	184(%rsp), %rax
	movq	%rax,  72(%rsp)		/* C   */
	movq	192(%rsp), %rax
	movq	%rax,  80(%rsp)		/* D   */
	movq	200(%rsp), %rax
	movq	%rax,  88(%rsp)		/* G   */

	/* ---------- E = A (ni x nk) * B (nk x nj) ---------- */
	movq	 0(%rsp), %rdi		/* M = ni  */
	movq	 8(%rsp), %rsi		/* N = nj  */
	movq	16(%rsp), %rdx		/* K = nk  */
	movq	48(%rsp), %r8		/* A       */
	movq	56(%rsp), %r9		/* B       */
	movq	40(%rsp), %rbp		/* E       */
	GEMM	%rdi, %rsi, %rdx, %r8, %r9, %rbp

	/* ---------- F = C (nj x nm) * D (nm x nl) ---------- */
	movq	 8(%rsp), %rdi		/* M = nj  */
	movq	24(%rsp), %rsi		/* N = nl  */
	movq	32(%rsp), %rdx		/* K = nm  */
	movq	72(%rsp), %r8		/* C       */
	movq	80(%rsp), %r9		/* D       */
	movq	64(%rsp), %rbp		/* F       */
	GEMM	%rdi, %rsi, %rdx, %r8, %r9, %rbp

	/* ---------- G = E (ni x nj) * F (nj x nl) ---------- */
	movq	 0(%rsp), %rdi		/* M = ni  */
	movq	24(%rsp), %rsi		/* N = nl  */
	movq	 8(%rsp), %rdx		/* K = nj  */
	movq	40(%rsp), %r8		/* E       */
	movq	64(%rsp), %r9		/* F       */
	movq	88(%rsp), %rbp		/* G       */
	GEMM	%rdi, %rsi, %rdx, %r8, %r9, %rbp

	vzeroupper

	addq	$104, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
