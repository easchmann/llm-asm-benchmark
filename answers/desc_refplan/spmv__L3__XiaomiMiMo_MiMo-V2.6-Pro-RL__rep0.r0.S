/*
 * spmv: y = A * x for a sparse matrix A in CSR format.
 *
 *   void spmv(long nrows, long ncols,
 *             const long *rowptr, const long *col, const double *val,
 *             const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x,
 *   y is the 7th argument -> 8(%rsp) on entry.
 *
 * Only caller-saved registers are used; no stack frame is needed and no
 * other function is called.  Scalar (VEX-encoded) SSE/AVX double operations
 * are used since the column indices of the CSR entries are irregular.
 */

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	movq	8(%rsp), %r10		/* r10 = &y[0] (7th argument)      */
	testq	%rdi, %rdi
	jle	.Ldone			/* nrows <= 0 -> nothing to do     */

.Lrow:
	movq	(%rdx), %rax		/* rax = k   = rowptr[i]           */
	movq	8(%rdx), %rsi		/* rsi = end = rowptr[i+1]         */
	vpxor	%xmm0, %xmm0, %xmm0	/* sum = 0.0                       */

.Lnnz:
	cmpq	%rsi, %rax
	jge	.Lstore			/* k >= end: end of this row       */
	movq	(%rcx,%rax,8), %r11	/* r11   = col[k]                  */
	vmovsd	(%r8,%rax,8), %xmm1	/* xmm1  = val[k]                  */
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1	/* xmm1 = val[k] * x[col[k]] */
	vaddsd	%xmm1, %xmm0, %xmm0	/* sum  += product                 */
	incq	%rax			/* k = k + 1                       */
	jmp	.Lnnz

.Lstore:
	vmovsd	%xmm0, (%r10)		/* y[i] = sum                      */
	addq	$8, %rdx		/* advance to &rowptr[i+1]         */
	addq	$8, %r10		/* advance to &y[i+1]              */
	decq	%rdi			/* one row finished                */
	jne	.Lrow

.Ldone:
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
