/* -------------------------------------------------------------------------
 * spmv.S -- sparse matrix-vector product for a matrix in CSR format
 *
 *   void spmv(long nrows, long ncols,
 *             const long *rowptr, const long *col,
 *             const double *val, const double *x, double *y);
 *
 *   y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * x86-64, System V AMD64 ABI, GNU assembler (AT&T syntax).
 *
 * Only caller-saved registers are used, so no prologue/epilogue is needed.
 * The code uses only the SSE2 subset that every x86-64 CPU implements; no
 * external functions are called and no assumptions are made about sizes.
 *
 * Register allocation
 *   %rdi  rows still to be processed (countdown)
 *   %rsi  write pointer into y
 *   %rdx  read pointer into rowptr (advances by 8 per row)
 *   %rcx  base pointer of col
 *   %r8   base pointer of val
 *   %r9   base pointer of x
 *   %r10  index k of the current nonzero of the current row
 *   %r11  number of nonzeros of the current row still to be processed
 *   %rax  scratch: column index col[k]
 *   %xmm0..%xmm3  partial sums (4 independent accumulators)
 *   %xmm4..%xmm7  scratch: val[k] * x[col[k]]
 * -------------------------------------------------------------------------
 */

	.text
	.globl	spmv
	.type	spmv, @function
	.p2align	4
spmv:
	movq	8(%rsp), %rsi		/* %rsi <- y (write pointer)          */
	testq	%rdi, %rdi
	jle	.Ldone			/* defensive: nrows <= 0             */

	.p2align	4
.Lrow:
	movq	(%rdx), %r10		/* k   = rowptr[i]                   */
	movq	8(%rdx), %r11		/* kend= rowptr[i+1]                 */
	addq	$8, %rdx		/* advance rowptr read pointer       */
	subq	%r10, %r11		/* n   = kend - k    (nonzeros)      */
	pxor	%xmm0, %xmm0		/* zero the first accumulator        */
	jle	.Lstore			/* n <= 0: empty row -> y[i] = +0.0  */
	cmpq	$4, %r11
	jl	.Ltail			/* only 1..3 nonzeros in this row    */

	pxor	%xmm1, %xmm1
	pxor	%xmm2, %xmm2
	pxor	%xmm3, %xmm3

	.p2align	4
.Lmain:

/* r10 = column of the first nonzero of the iteration                          */
	movq	(%rcx,%r10,8), %rax
	movsd	(%r8,%r10,8), %xmm4
	mulsd	(%r9,%rax,8), %xmm4
	addsd	%xmm4, %xmm0

	movq	8(%rcx,%r10,8), %rax
	movsd	8(%r8,%r10,8), %xmm5
	mulsd	(%r9,%rax,8), %xmm5
	addsd	%xmm5, %xmm1

	movq	16(%rcx,%r10,8), %rax
	movsd	16(%r8,%r10,8), %xmm6
	mulsd	(%r9,%rax,8), %xmm6
	addsd	%xmm6, %xmm2

	movq	24(%rcx,%r10,8), %rax
	movsd	24(%r8,%r10,8), %xmm7
	mulsd	(%r9,%rax,8), %xmm7
	addsd	%xmm7, %xmm3

	addq	$4, %r10
	subq	$4, %r11
	cmpq	$4, %r11
	jge	.Lmain

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0

	.p2align	4
.Ltail:
	testq	%r11, %r11
	jle	.Lstore

	movq	(%rcx,%r10,8), %rax
	movsd	(%r8,%r10,8), %xmm4
	mulsd	(%r9,%rax,8), %xmm4
	addsd	%xmm4, %xmm0
	decq	%r11
	jz	.Lstore

	movq	8(%rcx,%r10,8), %rax
	movsd	8(%r8,%r10,8), %xmm4
	mulsd	(%r9,%rax,8), %xmm4
	addsd	%xmm4, %xmm0
	decq	%r11
	jz	.Lstore

	movq	16(%rcx,%r10,8), %rax
	movsd	16(%r8,%r10,8), %xmm4
	mulsd	(%r9,%rax,8), %xmm4
	addsd	%xmm4, %xmm0

	.p2align	4
.Lstore:
	movsd	%xmm0, (%rsi)		/* y[i] = sum                        */
	addq	$8, %rsi
	decq	%rdi
	jg	.Lrow

.Ldone:
	ret

	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
