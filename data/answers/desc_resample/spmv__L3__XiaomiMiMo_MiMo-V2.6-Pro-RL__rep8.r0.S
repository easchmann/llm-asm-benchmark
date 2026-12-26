/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * CSR sparse matrix-vector product:
 *     y[i] = sum_{rowptr[i] <= j < rowptr[i+1]} val[j] * x[col[j]]
 *
 * System V AMD64 arguments:
 *     %rdi = nrows   %rsi = ncols   %rdx = rowptr   %rcx = col
 *     %r8  = val     %r9  = x       8(%rsp) = y
 *
 * Register usage inside the loop body:
 *     %rdi = rows remaining        %rdx = scan pointer through rowptr
 *     %rsi = index j of current nonzero
 *     %r10 = nonzero count of current row
 *     %rax = index of first nonzero of next row
 *     %r11 = temporary column index
 *     %rbx = output pointer (callee saved)
 *     %xmm0..%xmm7 = row accumulators, %xmm8 = temporary
 */

	.text
	.p2align 4
	.globl	spmv
	.type	spmv, @function
spmv:
	.cfi_startproc
	pushq	%rbx
	.cfi_def_cfa_offset 16
	.cfi_offset 3, -16

	movq	16(%rsp), %rbx		/* y */
	testq	%rdi, %rdi
	jz	.Ldone

	movq	(%rdx), %rax		/* start of row 0 = rowptr[0] */
	leaq	8(%rdx), %rdx		/* rdx -> &rowptr[1] */

	.p2align 4
.Lrow:
	movq	(%rdx), %r10		/* end = rowptr[i+1] */
	leaq	8(%rdx), %rdx
	movq	%rax, %rsi		/* j = start */
	movq	%r10, %rax		/* start of the next row = end */
	subq	%rsi, %r10		/* n = end - start */

	/* ---- long rows: 8 accumulators, 8 elements per iteration ---- */
	cmpq	$8, %r10
	jb	.Lsmall

	pxor	%xmm0, %xmm0
	pxor	%xmm1, %xmm1
	pxor	%xmm2, %xmm2
	pxor	%xmm3, %xmm3
	pxor	%xmm4, %xmm4
	pxor	%xmm5, %xmm5
	pxor	%xmm6, %xmm6
	pxor	%xmm7, %xmm7

	.p2align 4
.Lbig:
	movq	(%rcx,%rsi,8), %r11
	movsd	(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm0

	movq	8(%rcx,%rsi,8), %r11
	movsd	8(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm1

	movq	16(%rcx,%rsi,8), %r11
	movsd	16(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm2

	movq	24(%rcx,%rsi,8), %r11
	movsd	24(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm3

	movq	32(%rcx,%rsi,8), %r11
	movsd	32(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm4

	movq	40(%rcx,%rsi,8), %r11
	movsd	40(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm5

	movq	48(%rcx,%rsi,8), %r11
	movsd	48(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm6

	movq	56(%rcx,%rsi,8), %r11
	movsd	56(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm7

	addq	$8, %rsi
	subq	$8, %r10
	cmpq	$8, %r10
	jae	.Lbig

	testq	%r10, %r10
	jz	.Lsum

	/* ---- remainder: 4 at a time ---- */
	cmpq	$4, %r10
	jb	.Ltail1

	movq	(%rcx,%rsi,8), %r11
	movsd	(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm0

	movq	8(%rcx,%rsi,8), %r11
	movsd	8(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm1

	movq	16(%rcx,%rsi,8), %r11
	movsd	16(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm2

	movq	24(%rcx,%rsi,8), %r11
	movsd	24(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm3

	addq	$4, %rsi
	subq	$4, %r10

	/* ---- single elements ---- */
.Ltail1:
	testq	%r10, %r10
	jz	.Lsum
	movq	(%rcx,%rsi,8), %r11
	movsd	(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm0
	addq	$1, %rsi
	subq	$1, %r10
	jnz	.Ltail1

.Lsum:
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	addsd	%xmm5, %xmm0
	addsd	%xmm6, %xmm0
	addsd	%xmm7, %xmm0
	jmp	.Lstore

	/* ---- short / empty rows ---- */
	.p2align 4
.Lsmall:
	cmpq	$1, %r10
	je	.Lsmall1
	jb	.Lsmall0		/* n == 0 */
	pxor	%xmm0, %xmm0
	.p2align 4
.Lsmallloop:
	movq	(%rcx,%rsi,8), %r11
	movsd	(%r8,%rsi,8), %xmm8
	mulsd	(%r9,%r11,8), %xmm8
	addsd	%xmm8, %xmm0
	addq	$1, %rsi
	subq	$1, %r10
	jnz	.Lsmallloop
	jmp	.Lstore

.Lsmall1:
	movq	(%rcx,%rsi,8), %r11
	movsd	(%r8,%rsi,8), %xmm0
	mulsd	(%r9,%r11,8), %xmm0
	jmp	.Lstore

.Lsmall0:
	pxor	%xmm0, %xmm0

	/* ---- next row ---- */
.Lstore:
	movsd	%xmm0, (%rbx)
	addq	$8, %rbx
	subq	$1, %rdi
	jnz	.Lrow

.Ldone:
	popq	%rbx
	.cfi_def_cfa_offset 8
	ret
	.cfi_endproc
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
