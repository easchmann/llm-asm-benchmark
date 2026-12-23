/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   %rdi = nrows, %rsi = ncols (not needed), %rdx = rowptr,
 *   %rcx = col,   %r8  = val,               %r9  = x,  8(%rsp) = y
 *
 * Computes, for every row i:
 *   y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1}  val[k] * x[col[k]]
 *
 * The elements of each row are accumulated strictly in storage order
 * with separate mulsd/addsd operations, so the rounded result is
 * exactly that of the obvious scalar C loop.  The inner loops are
 * unrolled (the loads are interleaved) and long rows get look-ahead
 * prefetches of the gathered x values; the prefetch index is clamped
 * to be inside the row, so no out-of-range memory is ever read.
 */

	.text
	.globl	spmv
	.type	spmv, @function
	.p2align	4
spmv:
	movq	8(%rsp), %rsi		/* y                       */
	pushq	%rbx			/* %rbx = last index of row */

	.p2align	4
.Lrow:
	movq	(%rdx), %rax		/* k    = rowptr[i]        */
	movq	8(%rdx), %rbx		/* stop = rowptr[i+1]      */
	addq	$8, %rdx		/* advance rowptr pointer  */
	pxor	%xmm1, %xmm1		/* sum = 0.0               */

	cmpq	%rbx, %rax
	jae	.Lstore			/* empty row -> y[i] = 0.0 */

	movq	%rbx, %r11
	subq	%rax, %r11		/* n = nonzeros of the row */
	cmpq	$8, %r11
	jae	.Lbig			/* long row: unrolled body */

	.p2align	4
.Lsmall:				/* 1 .. 7 elements         */
	movq	(%rcx,%rax,8), %r10	/* c = col[k]              */
	movsd	(%r8,%rax,8), %xmm0	/* v = val[k]              */
	mulsd	(%r9,%r10,8), %xmm0	/* v * x[c]                */
	addsd	%xmm0, %xmm1		/* sum += v * x[c]         */
	addq	$1, %rax
	cmpq	%rbx, %rax
	jb	.Lsmall
	jmp	.Lstore

	.p2align	4
.Lbig:
	/* look-ahead prefetch of the gathered x element */
	leaq	32(%rax), %r11
	leaq	-1(%rbx), %r10
	cmpq	%r10, %r11
	cmovaq	%r10, %r11		/* clamp inside the row    */
	movq	(%rcx,%r11,8), %r11
	prefetcht0	(%r9,%r11,8)
	prefetcht0	256(%rcx,%rax,8)	/* col/val streams         */
	prefetcht0	256(%r8,%rax,8)

	/* eight elements, accumulation strictly in order      */
	movq	(%rcx,%rax,8), %r10
	movsd	(%r8,%rax,8), %xmm0
	mulsd	(%r9,%r10,8), %xmm0
	addsd	%xmm0, %xmm1

	movq	8(%rcx,%rax,8), %r10
	movsd	8(%r8,%rax,8), %xmm0
	mulsd	(%r9,%r10,8), %xmm0
	addsd	%xmm0, %xmm1

	movq	16(%rcx,%rax,8), %r10
	movsd	16(%r8,%rax,8), %xmm0
	mulsd	(%r9,%r10,8), %xmm0
	addsd	%xmm0, %xmm1

	movq	24(%rcx,%rax,8), %r10
	movsd	24(%r8,%rax,8), %xmm0
	mulsd	(%r9,%r10,8), %xmm0
	addsd	%xmm0, %xmm1

	movq	32(%rcx,%rax,8), %r10
	movsd	32(%r8,%rax,8), %xmm0
	mulsd	(%r9,%r10,8), %xmm0
	addsd	%xmm0, %xmm1

	movq	40(%rcx,%rax,8), %r10
	movsd	40(%r8,%rax,8), %xmm0
	mulsd	(%r9,%r10,8), %xmm0
	addsd	%xmm0, %xmm1

	movq	48(%rcx,%rax,8), %r10
	movsd	48(%r8,%rax,8), %xmm0
	mulsd	(%r9,%r10,8), %xmm0
	addsd	%xmm0, %xmm1

	movq	56(%rcx,%rax,8), %r10
	movsd	56(%r8,%rax,8), %xmm0
	mulsd	(%r9,%r10,8), %xmm0
	addsd	%xmm0, %xmm1

	addq	$8, %rax
	leaq	8(%rax), %r11
	cmpq	%rbx, %r11
	jbe	.Lbig			/* another full group of 8 */

	cmpq	%rbx, %rax
	jb	.Lsmall			/* 1 .. 7 elements left    */

.Lstore:
	movsd	%xmm1, (%rsi)		/* y[i] = sum              */
	addq	$8, %rsi
	decq	%rdi
	jg	.Lrow

	popq	%rbx
	ret

	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
