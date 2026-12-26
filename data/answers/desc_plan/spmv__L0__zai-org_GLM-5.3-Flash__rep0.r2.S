/* spmv -- CSR sparse matrix-vector product (y = A * x), AVX2, AT&T syntax.
 *
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col, const double *val,
 *           const double *x, double *y)
 *
 * System V AMD64: rdi=nrows, rsi=ncols(unused), rdx=rowptr, rcx=col,
 *                 r8=val, r9=x, 8(%rsp) on entry = y
 *
 * Rows are processed one at a time.  The inner loop over the row's
 * nonzeros is vectorized 4 doubles per iteration.  The x values are
 * fetched with four scalar loads (x[col[k]] .. x[col[k+3]]) and merged
 * into a YMM vector; this deliberately avoids vgatherdpd, whose AVX2
 * mask register is destructively zeroed after execution and whose
 * dest/mask operand roles are easy to mix up -- the plain-load version
 * has no such hazards.
 *
 * A scalar tail handles the last 0-3 nonzeros of each row.  The
 * col/val cursors and the global element counter k advance
 * monotonically across rows and are initialized from rowptr[0], so
 * no per-row pointer reset is needed.
 */

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	push	%rbx
	mov	%rdx, %r10			/* r10 = rowptr base            */
	mov	16(%rsp), %rbx			/* rbx = y (7th arg, now +16)   */
	xor	%rsi, %rsi			/* rsi = row index i = 0        */
	mov	(%r10), %rax			/* rax = k = rowptr[0]          */
	lea	(%rcx,%rax,8), %rcx		/* rcx = &col[k]                */
	lea	(%r8,%rax,8), %r8		/* r8  = &val[k]                */

.Lrow_loop:
	test	%rdi, %rdi
	jz	.Ldone

	/* r11 = rowptr[i+1] (rax == rowptr[i] already, from previous row) */
	mov	8(%r10,%rsi,8), %r11
	vxorpd	%xmm0, %xmm0, %xmm0		/* vector accumulator  = 0      */
	vxorpd	%xmm5, %xmm5, %xmm5		/* scalar tail accumulator = 0  */

	/* ---- vector loop: 4 nonzeros per iteration ---- */
.Lvec:
	mov	%r11, %rdx
	sub	%rax, %rdx			/* remaining = row_end - k      */
	cmp	$4, %rdx
	jb	.Ltail

	/* Build the x-vector [x[col[k]], x[col[k+1]], x[col[k+2]], x[col[k+3]]]
	 * with scalar loads; each 128-bit VEX load zeroes the upper YMM half,
	 * so vinsertf128 yields a fully defined YMM. */
	mov	(%rcx), %rdx			/* col[k]                       */
	vmovsd	(%r9,%rdx,8), %xmm2		/* xmm2 low  = x[col[k]]        */
	mov	8(%rcx), %rdx			/* col[k+1]                     */
	vmovhpd	(%r9,%rdx,8), %xmm2, %xmm2	/* xmm2 = [x0, x1]              */
	mov	16(%rcx), %rdx			/* col[k+2]                     */
	vmovsd	(%r9,%rdx,8), %xmm3		/* xmm3 low  = x[col[k+2]]      */
	mov	24(%rcx), %rdx			/* col[k+3]                     */
	vmovhpd	(%r9,%rdx,8), %xmm3, %xmm3	/* xmm3 = [x2, x3]              */
	vinsertf128 $1, %xmm3, %ymm2, %ymm2	/* ymm2 = [x0, x1, x2, x3]      */

	/* acc += val[k..k+3] * x[...] */
	vmovupd	(%r8), %ymm6
	vmulpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	add	$32, %rcx
	add	$32, %r8
	add	$4, %rax
	jmp	.Lvec

	/* ---- scalar tail: 0..3 remaining nonzeros ---- */
.Ltail:
	cmp	%r11, %rax
	je	.Lstore
	mov	(%rcx), %rdx			/* col[k]                       */
	vmovsd	(%r8), %xmm7			/* val[k]                       */
	vmulsd	(%r9,%rdx,8), %xmm7, %xmm7	/* val[k] * x[col[k]]           */
	vaddsd	%xmm7, %xmm5, %xmm5
	add	$8, %rcx
	add	$8, %r8
	inc	%rax
	jmp	.Ltail

	/* ---- store y[i] = horizontal sum of acc + tail sum ---- */
.Lstore:
	vextractf128 $1, %ymm0, %xmm6		/* xmm6 = [p2, p3]              */
	vaddpd	%xmm0, %xmm6, %xmm6		/* xmm6 = [p0+p2, p1+p3]        */
	vhaddpd	%xmm6, %xmm6, %xmm6		/* xmm6 low = full vector sum   */
	vaddsd	%xmm6, %xmm5, %xmm5		/* add scalar-tail sum          */
	vmovsd	%xmm5, (%rbx,%rsi,8)		/* y[i] = row sum               */

	inc	%rsi
	dec	%rdi
	jmp	.Lrow_loop

.Ldone:
	pop	%rbx
	ret
	.size	spmv, .-spmv
