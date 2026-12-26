/* gemm.S -- C := alpha*A*B + beta*C
 *
 *   void gemm(long ni, long nj, long nk, double alpha, double beta,
 *             double *C, const double *A, const double *B)
 *
 *   A : ni x nk (row-major, lda = nk)
 *   B : nk x nj (row-major, ldb = nj)
 *   C : ni x nj (row-major, ldc = nj)
 *
 * SysV AMD64:
 *   rdi = ni, rsi = nj, rdx = nk,
 *   xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

	.text
	.globl	gemm
	.type	gemm, @function
	.align	16
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* broadcast the scalars */
	vbroadcastsd	%xmm0, %ymm0		/* ymm0 = alpha x4 */
	vbroadcastsd	%xmm1, %ymm1		/* ymm1 = beta  x4 */

	movq	%rdi, %r10			/* i counter (rows of C left) */

	movq	%rsi, %r11
	shlq	$3, %r11			/* r11 = nj*8  (row stride of B and C) */
	movq	%rdx, %rbx
	shlq	$3, %rbx			/* rbx = nk*8  (row stride of A) */

	movq	%rcx, %r12			/* r12 = &C[i][0] */
	movq	%r8,  %r13			/* r13 = &A[i][0] */

	/* ni >= 1, nj >= 1, nk >= 1 are guaranteed */

.Li_loop:
/* ---------------------------------------------------------------- *
 *  Step 1:  C[i][0..nj-1] *= beta                                  *
 * ---------------------------------------------------------------- */
	movq	%r12, %rax			/* running C pointer */
	movq	%rsi, %rcx
	subq	$4, %rcx
	js	.Lscale_tail
	.align	16
.Lscale_vec:
	vmulpd	(%rax), %ymm1, %ymm2
	vmovupd	%ymm2, (%rax)
	addq	$32, %rax
	subq	$4, %rcx
	jns	.Lscale_vec
.Lscale_tail:
	addq	$4, %rcx			/* 0..3 elements left */
	jz	.Lscale_done
.Lscale_scalar:
	vmulsd	(%rax), %xmm1, %xmm2
	vmovsd	%xmm2, (%rax)
	addq	$8, %rax
	decq	%rcx
	jnz	.Lscale_scalar
.Lscale_done:

/* ---------------------------------------------------------------- *
 *  Step 2:  for k:  C[i][*] += (alpha*A[i][k]) * B[k][*]           *
 * ---------------------------------------------------------------- */
	movq	%rdx, %r14			/* k counter */
	movq	%r13, %r15			/* &A[i][k] */
	movq	%r9,  %rbp			/* &B[k][0] */

	.align	16
.Lk_loop:
	vbroadcastsd	(%r15), %ymm3		/* A[i][k] x4 */
	vmulpd	%ymm0, %ymm3, %ymm3		/* ymm3 = alpha*A[i][k] x4 */

	movq	%r12, %rax			/* C row pointer */
	movq	%rbp, %rcx			/* B row pointer */
	movq	%rsi, %r8			/* j counter */

	subq	$8, %r8
	js	.Lj4_check
	.align	16
.Lj8:
	vmulpd	(%rcx),   %ymm3, %ymm4
	vmulpd	32(%rcx), %ymm3, %ymm5
	vaddpd	(%rax),   %ymm4, %ymm4
	vaddpd	32(%rax), %ymm5, %ymm5
	vmovupd	%ymm4, (%rax)
	vmovupd	%ymm5, 32(%rax)
	addq	$64, %rax
	addq	$64, %rcx
	subq	$8, %r8
	jns	.Lj8

.Lj4_check:
	/* here remaining = r8 + 8, in 0..7 */
	addq	$4, %r8				/* r8 = remaining - 4 */
	js	.Lj_tail_adj
	vmulpd	(%rcx), %ymm3, %ymm4
	vaddpd	(%rax), %ymm4, %ymm4
	vmovupd	%ymm4, (%rax)
	addq	$32, %rax
	addq	$32, %rcx
	jmp	.Lj_tail			/* tail count = r8 (0..3) */
.Lj_tail_adj:
	addq	$4, %r8				/* tail count = remaining (0..3) */
.Lj_tail:
	testq	%r8, %r8
	jz	.Lj_done
.Lj_scalar:
	vmulsd	(%rcx), %xmm3, %xmm4
	vaddsd	(%rax), %xmm4, %xmm4
	vmovsd	%xmm4, (%rax)
	addq	$8, %rax
	addq	$8, %rcx
	decq	%r8
	jnz	.Lj_scalar
.Lj_done:

	addq	$8, %r15			/* next element of A row */
	addq	%r11, %rbp			/* next row of B */
	decq	%r14
	jnz	.Lk_loop

	addq	%r11, %r12			/* next row of C */
	addq	%rbx, %r13			/* next row of A */
	decq	%r10
	jnz	.Li_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
