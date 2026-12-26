/* gesummv.S -- x86-64 (System V) implementation of gesummv
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * On entry (System V AMD64 ABI):
 *   %rdi = n,  %xmm0 = alpha,  %xmm1 = beta,
 *   %rsi = A, %rdx = B, %rcx = tmp, %r8 = x, %r9 = y
 *
 * For every row i (A and B are n x n, stored row major):
 *   tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * sum_{j=0}^{n-1} B[i*n+j] * x[j]
 *
 * The two matrix-vector products are fused into a single pass over the
 * elements of a row, so the rows of A/B and the vector x are read once.
 *
 * The inner loop works on 4 consecutive columns at a time with packed
 * double AVX instructions; the remaining 0..3 columns of a row are handled
 * with scalar SSE2 code.  No FMA is used (only separate load/mul/add), so
 * the arithmetic has the usual double-precision rounding behaviour.
 *
 * Register allocation (all caller-saved, no stack frame is used):
 *   %rdi  = n (constant)
 *   %rax  = row counter
 *   %rsi  = A pointer (advances, rows of A are contiguous)
 *   %rdx  = B pointer (advances, rows of B are contiguous)
 *   %rcx  = tmp pointer (advances)
 *   %r8   = x base (constant)
 *   %r9   = y pointer (advances)
 *   %r10  = x pointer for the current row (reset each row)
 *   %r11  = number of columns still to process for the current row
 *   %ymm2 = 4 packed partial sums of A[i]*x
 *   %ymm3 = 4 packed partial sums of B[i]*x
 *   %xmm6 = scalar remainder sum for A[i]*x
 *   %xmm7 = scalar remainder sum for B[i]*x
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
	.p2align	4

gesummv:
	movq	%rdi, %rax		/* row counter = n */
	testq	%rax, %rax
	jle	.Ldone			/* nothing to do when n <= 0 */

	.p2align	4
.Lrow:
	movq	%r8, %r10		/* x pointer back to x[0] */
	movq	%rdi, %r11		/* columns left = n */

	vxorpd	%ymm2, %ymm2, %ymm2	/* A accumulators  = 0 */
	vxorpd	%ymm3, %ymm3, %ymm3	/* B accumulators  = 0 */
	vxorpd	%xmm6, %xmm6, %xmm6	/* A remainder sum = 0 */
	vxorpd	%xmm7, %xmm7, %xmm7	/* B remainder sum = 0 */

	cmpq	$4, %r11
	jb	.Ltail			/* n < 4: only scalar code */

	/* ---- 4 columns per iteration ---- */
	.p2align	4
.Lvloop:
	vmovupd	(%rsi), %ymm4		/* A[i][j..j+3] */
	vmovupd	(%rdx), %ymm5		/* B[i][j..j+3] */
	vmovupd	(%r10), %ymm8		/* x[j..j+3]    */
	vmulpd	%ymm8, %ymm4, %ymm4	/* A * x */
	vmulpd	%ymm8, %ymm5, %ymm5	/* B * x */
	vaddpd	%ymm4, %ymm2, %ymm2	/* accA += A * x */
	vaddpd	%ymm5, %ymm3, %ymm3	/* accB += B * x */
	addq	$32, %rsi
	addq	$32, %rdx
	addq	$32, %r10
	subq	$4, %r11
	cmpq	$4, %r11
	jae	.Lvloop

	/* ---- remaining 0..3 columns of this row ---- */
.Ltail:
	testq	%r11, %r11
	jz	.Lrowsum
	vmovsd	(%rsi), %xmm4		/* A[i][j] */
	vmovsd	(%rdx), %xmm5		/* B[i][j] */
	vmovsd	(%r10), %xmm8		/* x[j]    */
	vmulsd	%xmm8, %xmm4, %xmm4
	vmulsd	%xmm8, %xmm5, %xmm5
	vaddsd	%xmm4, %xmm6, %xmm6	/* accA_tail += ... */
	vaddsd	%xmm5, %xmm7, %xmm7	/* accB_tail += ... */
	addq	$8, %rsi
	addq	$8, %rdx
	addq	$8, %r10
	decq	%r11
	jnz	.Ltail

	/* ---- horizontal reduction and row epilogue ---- */
.Lrowsum:
	vextractf128	$1, %ymm2, %xmm4	/* high 2 partial sums of A */
	vaddpd	%xmm4, %xmm2, %xmm2		/* (a0+a2, a1+a3) */
	vpermilpd	$1, %xmm2, %xmm4	/* swapped halves  */
	vaddsd	%xmm4, %xmm2, %xmm2		/* a0+a1+a2+a3     */
	vaddsd	%xmm6, %xmm2, %xmm2		/* + tail sum A    */

	vextractf128	$1, %ymm3, %xmm4	/* high 2 partial sums of B */
	vaddpd	%xmm4, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm7, %xmm3, %xmm3		/* + tail sum B    */

	vmovsd	%xmm2, (%rcx)			/* tmp[i] = sumA   */
	addq	$8, %rcx

	vmulsd	%xmm0, %xmm2, %xmm2		/* alpha * sumA    */
	vmulsd	%xmm1, %xmm3, %xmm3		/* beta  * sumB    */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)			/* y[i] = ...      */
	addq	$8, %r9

	decq	%rax				/* next row */
	jnz	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
