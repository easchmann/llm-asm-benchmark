/*
 * atax:  y = A^T * (A * x)
 *
 *     tmp[i] = sum_j A[i][j] * x[j]        (i = 0 .. m-1)
 *     y[j]   = sum_i A[i][j] * tmp[i]      (j = 0 .. n-1)
 *
 * A is m x n, row-major.  Signature (System V AMD64):
 *     void atax(long m, long n, const double *A,
 *               const double *x, double *y, double *tmp);
 *
 * Two row-major sweeps of A, no function calls, AVX/AVX2 + AVX-128
 * scalar ops only (no AVX-512, no FMA).
 *
 * Registers:
 *   %rdi m, %rsi n, %rdx A, %rcx x, %r8 y, %r9 tmp   (never modified)
 *   %rbx  kv = n >> 2   (4-double vector blocks per row, set once)
 *   %r12  ks = n & 3    (scalar leftovers per row, set once)
 *   %r14  row counter
 *   %rax  inner loop counter
 *   %r10  curA (walks one whole row of A per outer iteration)
 *   %r11  curT (pass 1) / curY (pass 2)
 *   %r15  curX (pass 1) / curT (pass 2)
 */

	.text
	.globl	atax
	.type	atax, @function
	.p2align 4
atax:
	pushq	%rbx
	pushq	%r12
	pushq	%r13		/* not used; 5 pushes keep %rsp 16-byte aligned */
	pushq	%r14
	pushq	%r15

	/* kv = n >> 2 (vector blocks of 4 doubles), ks = n & 3 (tail doubles) */
	movq	%rsi, %rbx
	shrq	$2, %rbx
	movq	%rsi, %r12
	andq	$3, %r12

	vxorpd	%ymm0, %ymm0, %ymm0		/* zero constant (y) */

	/* ------------------------------------------------------------------
	 * PASS 1 : tmp[i] = dot(row_i of A, x)
	 * ----------------------------------------------------------------*/
	movq	%rdi, %r14			/* rows left = m */
	movq	%rdx, %r10			/* curA = A */
	movq	%r9, %r11			/* curT = tmp */

.Lp1_row:
	vxorpd	%ymm8, %ymm8, %ymm8		/* 4 independent accumulators */
	vxorpd	%ymm9, %ymm9, %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11
	vxorpd	%xmm12, %xmm12, %xmm12		/* scalar tail accumulator */

	movq	%rcx, %r15			/* curX = x (reset each row) */
	movq	%rbx, %rax			/* rax = kv */
	cmpq	$4, %rax
	jb	.Lp1_vec			/* fewer than 16 columns */

	/* --- 16 doubles per iteration (4 vectors) --- */
	.p2align 4
.Lp1_unroll:
	vmovupd	(%r10), %ymm2
	vmovupd	(%r15), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm8, %ymm8

	vmovupd	32(%r10), %ymm2
	vmovupd	32(%r15), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm9, %ymm9

	vmovupd	64(%r10), %ymm2
	vmovupd	64(%r15), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm10, %ymm10

	vmovupd	96(%r10), %ymm2
	vmovupd	96(%r15), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm11, %ymm11

	addq	$128, %r10
	addq	$128, %r15
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lp1_unroll
	/* now %rax == kv & 3 */

	/* --- remaining whole vectors (4 doubles each), 0..3 of them --- */
.Lp1_vec:
	testq	%rax, %rax
	jz	.Lp1_scalar
.Lp1_vec_loop:
	vmovupd	(%r10), %ymm2
	vmovupd	(%r15), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm11, %ymm11
	addq	$32, %r10
	addq	$32, %r15
	decq	%rax
	jnz	.Lp1_vec_loop

	/* --- scalar tail: ks = n & 3 doubles --- */
.Lp1_scalar:
	movq	%r12, %rax
	testq	%rax, %rax
	jz	.Lp1_reduce
.Lp1_scalar_loop:
	vmovsd	(%r10), %xmm2
	vmovsd	(%r15), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm12, %xmm12
	addq	$8, %r10
	addq	$8, %r15
	decq	%rax
	jnz	.Lp1_scalar_loop

	/* --- horizontal reduction: 4 lanes + tail -> one double --- */
.Lp1_reduce:
	vaddpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm10, %ymm8, %ymm8
	vaddpd	%ymm11, %ymm8, %ymm8
	vextractf128	$1, %ymm8, %xmm2
	vaddpd	%xmm2, %xmm8, %xmm8		/* 2 lane sums */
	vmovhlps %xmm8, %xmm8, %xmm3		/* xmm3[0] = xmm8[1] */
	vaddsd	%xmm3, %xmm8, %xmm8
	vaddsd	%xmm12, %xmm8, %xmm8		/* + scalar tail */
	vmovsd	%xmm8, (%r11)
	addq	$8, %r11

	decq	%r14
	jnz	.Lp1_row
	/* %r10 now points one past the end of A used; = A + m*n doubles */

	/* ------------------------------------------------------------------
	 * Zero y (n doubles): y is output only.
	 * ----------------------------------------------------------------*/
	movq	%r8, %r11
	movq	%rbx, %rax
	testq	%rax, %rax
	jz	.Lzero_scalar
.Lzero_vec:
	vmovupd	%ymm0, (%r11)
	addq	$32, %r11
	decq	%rax
	jnz	.Lzero_vec
.Lzero_scalar:
	movq	%r12, %rax
	testq	%rax, %rax
	jz	.Lp2_setup
.Lzero_scalar_loop:
	vmovsd	%xmm0, (%r11)
	addq	$8, %r11
	decq	%rax
	jnz	.Lzero_scalar_loop

	/* ------------------------------------------------------------------
	 * PASS 2 : y += tmp[i] * row_i of A     (i = 0 .. m-1)
	 * ----------------------------------------------------------------*/
.Lp2_setup:
	movq	%rdi, %r14			/* rows left = m */
	movq	%rdx, %r10			/* curA = A (restart) */
	movq	%r9, %r15			/* curT = tmp */

.Lp2_row:
	movq	%r8, %r11			/* curY = y (reset each row) */

	vbroadcastsd (%r15), %ymm1		/* tmp[i] in all 4 lanes
						   (AVX1 fallback: vbroadcastsd
						    %xmm1 then vinsertf128 $1) */

	movq	%rbx, %rax
	testq	%rax, %rax
	jz	.Lp2_scalar
	.p2align 4
.Lp2_vec:
	vmovupd	(%r10), %ymm3
	vmovupd	(%r11), %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm2
	vmovupd	%ymm2, (%r11)
	addq	$32, %r10
	addq	$32, %r11
	decq	%rax
	jnz	.Lp2_vec

.Lp2_scalar:
	movq	%r12, %rax
	testq	%rax, %rax
	jz	.Lp2_next
.Lp2_scalar_loop:
	vmovsd	(%r10), %xmm3
	vmovsd	(%r11), %xmm2
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm2, %xmm3, %xmm2
	vmovsd	%xmm2, (%r11)
	addq	$8, %r10
	addq	$8, %r11
	decq	%rax
	jnz	.Lp2_scalar_loop

.Lp2_next:
	addq	$8, %r15			/* next tmp element */
	decq	%r14
	jnz	.Lp2_row

	/* ---------------- epilogue ---------------- */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
