/* spmv: y = A * x for a sparse matrix A in CSR format.
 *
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col, const double *val,
 *           const double *x, double *y);
 *
 * System V AMD64: rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 * r8 = val, r9 = x, and y is the 7th argument -> 8(%rsp) on entry.
 * Only caller-saved registers are used, so nothing needs to be saved.
 */

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	movq	8(%rsp), %r10		/* r10 = y                     */
	testq	%rdi, %rdi		/* nrows > 0 is guaranteed     */
	jle	.Ldone

.Lrow:					/* one row per iteration       */
	movq	(%rdx), %rax		/* rax = k = rowptr[i]         */
	movq	8(%rdx), %rsi		/* rsi = end = rowptr[i + 1]   */
	xorpd	%xmm0, %xmm0		/* s = 0.0 (+0.0)              */
	cmpq	%rsi, %rax
	jge	.Lnext			/* empty row -> y[i] = 0.0     */

.Lnz:					/* accumulate in order of k    */
	movq	(%rcx,%rax,8), %r11	/* r11 = col[k]                */
	movsd	(%r8,%rax,8), %xmm1	/* xmm1 = val[k]               */
	mulsd	(%r9,%r11,8), %xmm1	/* xmm1 *= x[col[k]]           */
	addsd	%xmm1, %xmm0		/* s += xmm1                   */
	addq	$1, %rax		/* k++                         */
	cmpq	%rsi, %rax
	jl	.Lnz

.Lnext:
	movsd	%xmm0, (%r10)		/* y[i] = s                    */
	addq	$8, %rdx		/* rdx -> rowptr[i + 1]        */
	addq	$8, %r10		/* r10 -> y[i + 1]             */
	subq	$1, %rdi		/* remaining rows              */
	jne	.Lrow

.Ldone:
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
