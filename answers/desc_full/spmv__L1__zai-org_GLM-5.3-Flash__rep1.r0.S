/* spmv: sparse matrix (CSR) times dense vector.
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 arguments:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     stack[8(%rsp)] = y
 */
	.text
	.globl spmv
	.type  spmv, @function
	.p2align 4
spmv:
	/* Fetch y from the stack; ncols (rsi) is not needed, so reuse rsi
	   as the running output pointer. */
	mov	8(%rsp), %rsi		/* rsi = y */

	/* Register map for the main loop:
	   rdi - rows remaining (counter, from nrows down to 0)
	   rdx - running pointer into rowptr
	   rcx - col index array
	   r8  - val array
	   r9  - x
	   rsi - running pointer into y
	   r10 - current nonzero index k (also loop var)
	   r11 - end index of current row (exclusive)   */

.Lrow_loop:
	mov	(%rdx), %r10		/* k  = rowptr[i]   */
	mov	8(%rdx), %r11		/* e  = rowptr[i+1] */
	add	$8, %rdx		/* advance rowptr   */
	pxor	%xmm0, %xmm0		/* sum = 0.0        */

	cmp	%r11, %r10
	jge	.Lstore			/* empty row -> y[i] = 0 */

.Lnk:
	/* sum += val[k] * x[col[k]] */
	mov	(%rcx,%r10,8), %rax	/* col[k] */
	movsd	(%r8,%r10,8), %xmm1	/* val[k] */
	mulsd	(%r9,%rax,8), %xmm1	/* val[k] * x[col[k]] */
	addsd	%xmm1, %xmm0

	inc	%r10
	cmp	%r11, %r10
	jl	.Lnk

.Lstore:
	movsd	%xmm0, (%rsi)		/* y[i] = sum */
	add	$8, %rsi

	dec	%rdi
	jne	.Lrow_loop

	ret
	.size	spmv, .-spmv
