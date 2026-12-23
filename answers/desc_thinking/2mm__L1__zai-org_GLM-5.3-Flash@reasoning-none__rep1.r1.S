/*
 * mm2 - two matrix multiplications (2MM kernel)
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Computes (row-major doubles):
 *   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]        (tmp is ni x nj)
 *   D[i][j]   = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] (D is ni x nl)
 *   A: ni x nk, B: nk x nj, C: nj x nl
 *
 * System V AMD64, GNU as (AT&T syntax).
 * Argument mapping: rdi=ni rsi=nj rdx=nk rcx=nl
 *                   xmm0=alpha xmm1=beta r8=tmp r9=A
 *                   stack: B, C, D
 *
 * Strategy: for each output row keep one vector accumulator per
 * 4 columns and stream over the contraction index k, broadcasting
 * the scalar A[i][k] (resp. tmp[i][k]) once per k.  Columns are
 * handled in 16-, 4-, 2- and 1-wide pieces so all runtime sizes
 * >= 1 work exactly.  Only AVX(1) instructions are used (no FMA,
 * no AVX-512, no calls).  128-bit broadcasts of a single scalar use
 * vmovddup, which duplicates the 64-bit source into both lanes of
 * an XMM register (the AVX2 `vbroadcastsd m64, xmm` form is not
 * needed and not used).
 */

	.text
	.globl	mm2
	.type	mm2, @function

mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$48, %rsp

	/* save scalars and sizes (stack ptr args end up at +104/+112/+120) */
	vmovsd	%xmm0, (%rsp)			/* alpha */
	vmovsd	%xmm1, 8(%rsp)			/* beta */
	movq	%rsi, 16(%rsp)			/* nj (contraction count of phase 2) */
	movq	%rcx, 24(%rsp)			/* nl */
	movq	%rdi, 32(%rsp)			/* ni */

	/* pointers */
	movq	%r8,  %r12			/* tmp (current row) */
	movq	%r8,  %r15			/* tmp base (needed again in phase 2) */
	movq	%r9,  %r13			/* A (current row) */
	movq	104(%rsp), %r14			/* B */

	/* strides in bytes */
	movq	%rdx, %r10			/* nk */
	shlq	$3,  %rsi			/* rsi = nj*8 : B/tmp row stride */
	shlq	$3,  %rdx			/* rdx = nk*8 : A row stride */
	movq	%rdi, %r8			/* ni (row counter) */

	/* broadcasts */
	vbroadcastsd	(%rsp),  %ymm6		/* alpha, all lanes */
	vbroadcastsd	8(%rsp), %ymm7		/* beta,  all lanes */
	vmovddup	(%rsp),  %xmm8		/* alpha, both lanes */
	vmovddup	8(%rsp), %xmm9		/* beta,  both lanes */

/* ================= phase 1: tmp = alpha * A * B ================= */
.Lp1_row:
	xorq	%r11, %r11			/* byte offset of column block */
	movq	%rsi, %rbp			/* remaining bytes in this row */

	/* ---- 16 columns (4 x 256-bit chunks) per pass ---- */
.Lp1_b16:
	cmpq	$128, %rbp
	jb	.Lp1_b4
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	leaq	(%r14,%r11), %rbx		/* &B[0][j0] */
	movq	%r13, %rax			/* &A[i][0] */
	movq	%r10, %rcx			/* k = nk */
.Lp1_k16:
	vbroadcastsd	(%rax), %ymm4		/* A[i][k] -> all lanes */
	vmulpd	(%rbx), %ymm4, %ymm5
	vaddpd	%ymm0, %ymm5, %ymm0
	vmulpd	32(%rbx), %ymm4, %ymm5
	vaddpd	%ymm1, %ymm5, %ymm1
	vmulpd	64(%rbx), %ymm4, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm2
	vmulpd	96(%rbx), %ymm4, %ymm5
	vaddpd	%ymm3, %ymm5, %ymm3
	addq	$8, %rax
	addq	%rsi, %rbx
	decq	%rcx
	jne	.Lp1_k16
	vmulpd	%ymm0, %ymm6, %ymm0		/* * alpha */
	vmulpd	%ymm1, %ymm6, %ymm1
	vmulpd	%ymm2, %ymm6, %ymm2
	vmulpd	%ymm3, %ymm6, %ymm3
	vmovupd	%ymm0, (%r12,%r11)
	vmovupd	%ymm1, 32(%r12,%r11)
	vmovupd	%ymm2, 64(%r12,%r11)
	vmovupd	%ymm3, 96(%r12,%r11)
	addq	$128, %r11
	subq	$128, %rbp
	jmp	.Lp1_b16

	/* ---- 4 columns per pass ---- */
.Lp1_b4:
	cmpq	$32, %rbp
	jb	.Lp1_b2
	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r14,%r11), %rbx
	movq	%r13, %rax
	movq	%r10, %rcx
.Lp1_k4:
	vbroadcastsd	(%rax), %ymm4
	vmulpd	(%rbx), %ymm4, %ymm5
	vaddpd	%ymm0, %ymm5, %ymm0
	addq	$8, %rax
	addq	%rsi, %rbx
	decq	%rcx
	jne	.Lp1_k4
	vmulpd	%ymm0, %ymm6, %ymm0
	vmovupd	%ymm0, (%r12,%r11)
	addq	$32, %r11
	subq	$32, %rbp
	jmp	.Lp1_b4

	/* ---- 2 columns per pass ---- */
.Lp1_b2:
	cmpq	$16, %rbp
	jb	.Lp1_b1
	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r14,%r11), %rbx
	movq	%r13, %rax
	movq	%r10, %rcx
.Lp1_k2:
	vmovddup	(%rax), %xmm4		/* A[i][k] -> both lanes */
	vmulpd	(%rbx), %xmm4, %xmm5
	vaddpd	%xmm0, %xmm5, %xmm0
	addq	$8, %rax
	addq	%rsi, %rbx
	decq	%rcx
	jne	.Lp1_k2
	vmulpd	%xmm0, %xmm8, %xmm0
	vmovupd	%xmm0, (%r12,%r11)
	addq	$16, %r11
	subq	$16, %rbp
	jmp	.Lp1_b2

	/* ---- single column ---- */
.Lp1_b1:
	testq	%rbp, %rbp
	jz	.Lp1_next
	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r14,%r11), %rbx
	movq	%r13, %rax
	movq	%r10, %rcx
.Lp1_k1:
	vmovsd	(%rax), %xmm1			/* A[i][k] */
	vmulsd	(%rbx), %xmm1, %xmm1		/* * B[k][j] */
	vaddsd	%xmm0, %xmm1, %xmm0
	addq	$8, %rax
	addq	%rsi, %rbx
	decq	%rcx
	jne	.Lp1_k1
	vmulsd	%xmm0, %xmm8, %xmm0
	vmovsd	%xmm0, (%r12,%r11)
.Lp1_next:
	addq	%rdx, %r13			/* next A row */
	addq	%rsi, %r12			/* next tmp row */
	decq	%r8
	jne	.Lp1_row

/* ================= phase 2: D = beta*D + tmp*C ================= */
	movq	112(%rsp), %r14			/* C */
	movq	120(%rsp), %rbp			/* D (current row) */
	movq	%r15, %r13			/* tmp (current row) */
	movq	24(%rsp), %rdx
	shlq	$3, %rdx			/* rdx = nl*8 : C/D row stride */
	movq	32(%rsp), %r8			/* ni */

.Lp2_row:
	xorq	%r11, %r11
	movq	%rdx, %rdi			/* remaining bytes in this row */

	/* ---- 16 columns (4 x 256-bit chunks) per pass ---- */
.Lp2_b16:
	cmpq	$128, %rdi
	jb	.Lp2_b4
	vmulpd	(%rbp,%r11), %ymm7, %ymm0	/* beta * D[i][j..j+3] */
	vmulpd	32(%rbp,%r11), %ymm7, %ymm1
	vmulpd	64(%rbp,%r11), %ymm7, %ymm2
	vmulpd	96(%rbp,%r11), %ymm7, %ymm3
	leaq	(%r14,%r11), %rbx		/* &C[0][j0] */
	movq	%r13, %rax			/* &tmp[i][0] */
	movq	16(%rsp), %rcx			/* k = nj */
.Lp2_k16:
	vbroadcastsd	(%rax), %ymm4		/* tmp[i][k] -> all lanes */
	vmulpd	(%rbx), %ymm4, %ymm5
	vaddpd	%ymm0, %ymm5, %ymm0
	vmulpd	32(%rbx), %ymm4, %ymm5
	vaddpd	%ymm1, %ymm5, %ymm1
	vmulpd	64(%rbx), %ymm4, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm2
	vmulpd	96(%rbx), %ymm4, %ymm5
	vaddpd	%ymm3, %ymm5, %ymm3
	addq	$8, %rax
	addq	%rdx, %rbx
	decq	%rcx
	jne	.Lp2_k16
	vmovupd	%ymm0, (%rbp,%r11)
	vmovupd	%ymm1, 32(%rbp,%r11)
	vmovupd	%ymm2, 64(%rbp,%r11)
	vmovupd	%ymm3, 96(%rbp,%r11)
	addq	$128, %r11
	subq	$128, %rdi
	jmp	.Lp2_b16

	/* ---- 4 columns per pass ---- */
.Lp2_b4:
	cmpq	$32, %rdi
	jb	.Lp2_b2
	vmulpd	(%rbp,%r11), %ymm7, %ymm0
	leaq	(%r14,%r11), %rbx
	movq	%r13, %rax
	movq	16(%rsp), %rcx
.Lp2_k4:
	vbroadcastsd	(%rax), %ymm4
	vmulpd	(%rbx), %ymm4, %ymm5
	vaddpd	%ymm0, %ymm5, %ymm0
	addq	$8, %rax
	addq	%rdx, %rbx
	decq	%rcx
	jne	.Lp2_k4
	vmovupd	%ymm0, (%rbp,%r11)
	addq	$32, %r11
	subq	$32, %rdi
	jmp	.Lp2_b4

	/* ---- 2 columns per pass ---- */
.Lp2_b2:
	cmpq	$16, %rdi
	jb	.Lp2_b1
	vmulpd	(%rbp,%r11), %xmm9, %xmm0
	leaq	(%r14,%r11), %rbx
	movq	%r13, %rax
	movq	16(%rsp), %rcx
.Lp2_k2:
	vmovddup	(%rax), %xmm4		/* tmp[i][k] -> both lanes */
	vmulpd	(%rbx), %xmm4, %xmm5
	vaddpd	%xmm0, %xmm5, %xmm0
	addq	$8, %rax
	addq	%rdx, %rbx
	decq	%rcx
	jne	.Lp2_k2
	vmovupd	%xmm0, (%rbp,%r11)
	addq	$16, %r11
	subq	$16, %rdi
	jmp	.Lp2_b2

	/* ---- single column ---- */
.Lp2_b1:
	testq	%rdi, %rdi
	jz	.Lp2_next
	vmulsd	(%rbp,%r11), %xmm9, %xmm0	/* beta * D[i][j] */
	leaq	(%r14,%r11), %rbx
	movq	%r13, %rax
	movq	16(%rsp), %rcx
.Lp2_k1:
	vmovsd	(%rax), %xmm1			/* tmp[i][k] */
	vmulsd	(%rbx), %xmm1, %xmm1		/* * C[k][j] */
	vaddsd	%xmm0, %xmm1, %xmm0
	addq	$8, %rax
	addq	%rdx, %rbx
	decq	%rcx
	jne	.Lp2_k1
	vmovsd	%xmm0, (%rbp,%r11)
.Lp2_next:
	addq	%rsi, %r13			/* next tmp row */
	addq	%rdx, %rbp			/* next D row */
	decq	%r8
	jne	.Lp2_row

	vzeroupper
	addq	$48, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
