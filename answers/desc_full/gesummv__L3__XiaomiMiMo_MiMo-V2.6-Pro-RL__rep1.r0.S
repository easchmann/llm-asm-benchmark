/* gesummv.S -- x86-64 (System V) implementation of gesummv
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * On entry (System V AMD64 ABI):
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * For every row i (A and B are n x n, row major):
 *   tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * sum_{j=0}^{n-1} B[i*n+j] * x[j]
 *
 * The two matrix-vector products are fused into a single pass over the
 * elements of a row, so both rows of A/B and the vector x are touched once.
 *
 * Only SSE2 scalar double precision instructions are used (vmovsd/vmulsd/
 * vaddsd with VEX encoding).  The accumulators are updated in strictly
 * ascending j order and never re-associated, and no FMA is used, so the
 * results are bit-identical to the plain sequential double-precision
 * evaluation of the two sums (as done by the obvious C loops).
 *
 * Register allocation (all caller saved, no stack frame needed):
 *   rdi  = n (constant)
 *   rax  = row counter
 *   rsi  = A pointer  (advances across the row, ends up on the next row)
 *   rdx  = B pointer  (advances across the row)
 *   rcx  = tmp pointer (advances)
 *   r8   = x base (constant)
 *   r9   = y pointer (advances)
 *   r10  = x pointer within the current row
 *   r11  = remaining element count of the current row
 *   xmm2 = accumulator for sum(A[i]*x)
 *   xmm3 = accumulator for sum(B[i]*x)
 *   xmm0 = alpha (kept), xmm1 = beta (kept)
 */

	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	mov	rax, rdi		/* row counter */
	test	rax, rax
	jle	.Lreturn		/* nothing to do if n <= 0 */

.Lrow:
	mov	r10, r8			/* reset x pointer to x[0] */
	mov	r11, rdi		/* j counter = n */

	vxorpd	xmm2, xmm2, xmm2	/* accA = +0.0 */
	vxorpd	xmm3, xmm3, xmm3	/* accB = +0.0 */

	cmp	r11, 2
	jb	.Lodd			/* n == 1 rows: single element only */

	/* ---- two elements per iteration (order of the adds is preserved) ---- */
.Lpair:
	vmovsd	xmm4, [rsi]		/* A[i][j]   */
	vmovsd	xmm7, [r10]		/* x[j]      */
	vmulsd	xmm4, xmm4, xmm7
	vmovsd	xmm5, [rdx]		/* B[i][j]   */
	vmulsd	xmm5, xmm5, xmm7

	vmovsd	xmm6, [rsi+8]		/* A[i][j+1] */
	vmovsd	xmm8, [r10+8]		/* x[j+1]    */
	vmulsd	xmm6, xmm6, xmm8
	vmovsd	xmm9, [rdx+8]		/* B[i][j+1] */
	vmulsd	xmm9, xmm9, xmm8

	vaddsd	xmm2, xmm2, xmm4	/* accA += A[i][j]  *x[j]   */
	vaddsd	xmm3, xmm3, xmm5	/* accB += B[i][j]  *x[j]   */
	vaddsd	xmm2, xmm2, xmm6	/* accA += A[i][j+1]*x[j+1] */
	vaddsd	xmm3, xmm3, xmm9	/* accB += B[i][j+1]*x[j+1] */

	add	rsi, 16
	add	rdx, 16
	add	r10, 16
	sub	r11, 2
	cmp	r11, 2
	jae	.Lpair

	/* ---- at most one element left in this row ---- */
.Lodd:
	test	r11, r11
	jz	.Lrowend
	vmovsd	xmm7, [r10]		/* x[j]    */
	vmovsd	xmm4, [rsi]		/* A[i][j] */
	vmulsd	xmm4, xmm4, xmm7
	vaddsd	xmm2, xmm2, xmm4
	vmovsd	xmm4, [rdx]		/* B[i][j] */
	vmulsd	xmm4, xmm4, xmm7
	vaddsd	xmm3, xmm3, xmm4

	/* ---- finish row i: tmp[i] = sumA ; y[i] = alpha*sumA + beta*sumB ---- */
.Lrowend:
	vmovsd	[rcx], xmm2		/* tmp[i] = sum_A (scratch space) */
	add	rcx, 8

	vmulsd	xmm2, xmm2, xmm0	/* alpha * tmp[i]        */
	vmulsd	xmm3, xmm3, xmm1	/* beta  * sum_B         */
	vaddsd	xmm2, xmm2, xmm3
	vmovsd	[r9], xmm2		/* y[i]                  */
	add	r9, 8

	dec	rax			/* next row */
	jnz	.Lrow

.Lreturn:
	vzeroupper
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
