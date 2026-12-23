/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64:  n=%rdi  alpha=%xmm0  beta=%xmm1  A=%rsi  B=%rdx
 *                 tmp=%rcx  x=%r8     y=%r9
 * A, B are row-major n x n double matrices; tmp, x, y have n elements.
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	movq	%rdi, %r10
	shlq	$3, %r10		/* r10 = S = 8*n  (bytes per row) */

	/* ----------------------------------------------------------------------
	 * row loop: rsi = A row, rdx = B row, rcx = &tmp[i], r9 = &y[i],
	 *           r8 = &x[0] (rewound to the base after each row)
	 * -------------------------------------------------------------------- */
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	/* accA0 */
	vxorpd	%ymm4, %ymm4, %ymm4	/* accA1 */
	vxorpd	%ymm3, %ymm3, %ymm3	/* accB0 */
	vxorpd	%ymm5, %ymm5, %ymm5	/* accB1 */

	/* ---- vector part: floor(n/8) groups of 8 columns (64 bytes) ---- */
	movq	%r10, %rax
	shrq	$6, %rax			/* rax = floor(8n/64) = floor(n/8) */
	testq	%rax, %rax
	jz	.Lvecdone

	.p2align 4
.Lgroup:
	vmovupd	(%rsi), %ymm7			/* A[i][k .. k+3]   */
	vmovupd	32(%rsi), %ymm11		/* A[i][k+4 .. k+7] */
	vmovupd	(%r8), %ymm6			/* x[k .. k+3]      */
	vmovupd	32(%r8), %ymm12			/* x[k+4 .. k+7]    */

	vmulpd	%ymm6, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2		/* accA0 += A0 * x0 */
	vmulpd	%ymm12, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm4, %ymm4		/* accA1 += A1 * x1 */

	vmovupd	(%rdx), %ymm8			/* B[i][k .. k+3]   */
	vmovupd	32(%rdx), %ymm13		/* B[i][k+4 .. k+7] */
	vmulpd	%ymm6, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm3, %ymm3		/* accB0 += B0 * x0 */
	vmulpd	%ymm12, %ymm13, %ymm13
	vaddpd	%ymm13, %ymm5, %ymm5		/* accB1 += B1 * x1 */

	addq	$64, %rsi
	addq	$64, %rdx
	addq	$64, %r8
	decq	%rax
	jnz	.Lgroup

.Lvecdone:
	/* ---- reduce the 8 vector accumulators to two scalars ----
	 * dpA in %xmm9, dpB in %xmm10 (already 0.0 when no vector work ran) */
	vaddpd	%ymm4, %ymm2, %ymm2		/* accA = accA0 + accA1 */
	vaddpd	%ymm5, %ymm3, %ymm3		/* accB = accB0 + accB1 */
	vextractf128 $1, %ymm2, %xmm13
	vextractf128 $1, %ymm3, %xmm14
	vaddpd	%xmm13, %xmm2, %xmm9		/* [a0+a2, a1+a3]       */
	vaddpd	%xmm14, %xmm3, %xmm10		/* [b0+b2, b1+b3]       */
	vunpckhpd %xmm9, %xmm9, %xmm13		/* [a1+a3, .]           */
	vunpckhpd %xmm10, %xmm10, %xmm14	/* [b1+b3, .]           */
	vaddsd	%xmm13, %xmm9, %xmm9		/* dpA                  */
	vaddsd	%xmm14, %xmm10, %xmm10		/* dpB                  */

	/* ---- scalar residual: n mod 8 columns, increasing j order ---- */
	movq	%r10, %rax
	andq	$56, %rax			/* 8*(n mod 8) */
	shrq	$3, %rax			/* n mod 8     */
	testq	%rax, %rax
	jz	.Ltaildone

	.p2align 4
.Ltail:
	vmovsd	(%rsi), %xmm11			/* A[i][j] */
	vmovsd	(%r8), %xmm12			/* x[j]    */
	vmulsd	%xmm12, %xmm11, %xmm11
	vaddsd	%xmm11, %xmm9, %xmm9		/* dpA += A*x */
	vmovsd	(%rdx), %xmm11			/* B[i][j] */
	vmulsd	%xmm12, %xmm11, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10		/* dpB += B*x */
	addq	$8, %rsi
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rax
	jnz	.Ltail

.Ltaildone:
	/* ---- final stores ---- */
	vmovsd	%xmm9, (%rcx)			/* tmp[i] = dpA              */
	vmulsd	%xmm0, %xmm9, %xmm13		/* t1 = alpha * tmp[i]       */
	vmulsd	%xmm1, %xmm10, %xmm14		/* t2 = beta  * y[i]         */
	vaddsd	%xmm14, %xmm13, %xmm13		/* y[i] = t1 + t2            */
	vmovsd	%xmm13, (%r9)

	addq	$8, %rcx			/* &tmp[i+1] */
	addq	$8, %r9				/* &y[i+1]   */
	subq	%r10, %r8			/* x pointer back to x[0] */
						/* %rsi, %rdx already at next row */
	decq	%rdi
	jnz	.Lrow

	vzeroupper
	ret
	.size	gesummv, .-gesummv
