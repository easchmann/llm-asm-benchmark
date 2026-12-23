/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * CSR SpMV:  y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * System V AMD64 argument map (registers are exactly the ones used below):
 *      %rdi = nrows        (used as a countdown of rows still to write)
 *      %rsi = ncols        (not needed: x is indexed through col[])
 *      %rdx = rowptr       (nrows+1 longs)      -- running pointer, +8/row
 *      %rcx = col          (nnz longs)          -- fixed base
 *      %r8  = val          (nnz doubles)        -- fixed base
 *      %r9  = x            (ncols doubles)      -- fixed base
 *      8(%rsp)= y          (nrows doubles)      -- running pointer, +8/row
 *
 * Nothing is pushed or popped (no callee-saved register is touched and %rsp
 * never changes), so the argument at 8(%rsp) is read once at entry into %r10.
 * No function is called.
 *
 * Per row the products are split over four independent scalar accumulators
 * (an unrolled 4x inner block) plus a 1x tail loop; the four partial sums are
 * merged at the end of the row.  This keeps several multiply/add chains in
 * flight instead of a single latency-bound chain while reading every non-zero
 * of the row exactly once, and it works for every row length 0..nnz without
 * reading past rowptr[i+1].  SSE2 scalar double arithmetic is used throughout;
 * no alignment of any array is assumed and no AVX-512 is used.
 *
 * Edge cases:
 *   - empty row (rowptr[i+1] == rowptr[i]): both loops are skipped and the
 *     untouched zero accumulators produce y[i] = +0.0;
 *   - row length 1..3: only the tail loop runs;
 *   - row length 4m or 4m+r: m blocks of four elements and one tail of 0..3;
 *   - nrows = 1: the outer loop body runs exactly once;
 *   - last row reads rowptr[nrows], which exists (rowptr has nrows+1 elements).
 */

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	movq	8(%rsp), %r10		/* y base pointer */

.Lrow:
	movq	(%rdx), %rax		/* k    = rowptr[i]            */
	movq	8(%rdx), %rsi		/* kend = rowptr[i+1]          */
	subq	%rax, %rsi		/* n    = kend - k             */

	xorpd	%xmm1, %xmm1		/* four zeroed accumulators    */
	xorpd	%xmm2, %xmm2
	xorpd	%xmm3, %xmm3
	xorpd	%xmm4, %xmm4

	cmpq	$4, %rsi		/* n < 4 (or n <= 0): tail only */
	jl	.Ltail

	.p2align 4
.Lblock4:
	movq	(%rcx,%rax,8), %r11	/* col[k+0]              */
	movsd	(%r8,%rax,8), %xmm5	/* val[k+0]              */
	mulsd	(%r9,%r11,8), %xmm5	/* val[k+0] * x[col[..]] */
	addsd	%xmm5, %xmm1

	movq	8(%rcx,%rax,8), %r11	/* col[k+1]              */
	movsd	8(%r8,%rax,8), %xmm5	/* val[k+1]              */
	mulsd	(%r9,%r11,8), %xmm5
	addsd	%xmm5, %xmm2

	movq	16(%rcx,%rax,8), %r11	/* col[k+2]              */
	movsd	16(%r8,%rax,8), %xmm5	/* val[k+2]              */
	mulsd	(%r9,%r11,8), %xmm5
	addsd	%xmm5, %xmm3

	movq	24(%rcx,%rax,8), %r11	/* col[k+3]              */
	movsd	24(%r8,%rax,8), %xmm5	/* val[k+3]              */
	mulsd	(%r9,%r11,8), %xmm5
	addsd	%xmm5, %xmm4

	addq	$4, %rax		/* k   += 4              */
	subq	$4, %rsi		/* n   -= 4              */
	cmpq	$4, %rsi
	jge	.Lblock4

.Ltail:
	testq	%rsi, %rsi		/* 0..3 elements left (or <=0) */
	jle	.Lfinish

	.p2align 4
.Lloop1:
	movq	(%rcx,%rax,8), %r11	/* col[k]                */
	movsd	(%r8,%rax,8), %xmm5	/* val[k]                */
	mulsd	(%r9,%r11,8), %xmm5	/* val[k] * x[col[k]]    */
	addsd	%xmm5, %xmm1
	incq	%rax			/* k++                   */
	decq	%rsi			/* n--                   */
	jg	.Lloop1

.Lfinish:
	addsd	%xmm2, %xmm1		/* merge the 4 partial sums */
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1
	movsd	%xmm1, (%r10)		/* y[i] = s               */

	addq	$8, %rdx		/* &rowptr[i+1]           */
	addq	$8, %r10		/* &y[i+1]                */
	dec	%rdi			/* next row               */
	jg	.Lrow

	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
