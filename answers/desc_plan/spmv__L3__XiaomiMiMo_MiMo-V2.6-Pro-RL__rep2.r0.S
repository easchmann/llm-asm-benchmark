/*
 * spmv.S -- sparse matrix (CSR) times dense vector, x86-64 System V AMD64.
 *
 *   void spmv(long nrows, long ncols,
 *             const long *rowptr, const long *col,
 *             const double *val, const double *x, double *y);
 *
 *   y[i] = sum_{k = rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * Register map (no callee-saved register is used):
 *   rdi  rows remaining                 rsi  cursor over y[i]
 *   rdx  cursor over rowptr[i]          rcx  cursor over col[k]
 *   r8   cursor over val[k]             r9   base of x
 *   r10  scratch: column index          r11  vector-step counter (count/4)
 *   rax  scratch: count / tail counter (count%4)
 *   xmm5 scalar accumulator of the current row
 *   ymm0 4-lane accumulator of the current row
 */

	.text
	.globl	spmv
	.type	spmv, @function
	.p2align	4
spmv:
	/* 7th argument (y) lives at 8(%rsp); ncols (rsi) is never needed. */
	movq	8(%rsp), %rsi

	/* Guard for nrows <= 0 (the ABI preconditions say nrows >= 1). */
	testq	%rdi, %rdi
	jle	.Ldone

	/* Point the col/val cursors at the first nonzero entry rowptr[0].
	   Afterwards they only move forward: rows are contiguous in
	   col[]/val[], so no further pointer fixup is needed. */
	movq	(%rdx), %rax			/* rax = rowptr[0] */
	leaq	(%rcx,%rax,8), %rcx		/* rcx = col + rowptr[0] */
	leaq	(%r8,%rax,8), %r8		/* r8  = val + rowptr[0] */

	.p2align	4
.Lrow:
	vxorpd	%ymm0, %ymm0, %ymm0		/* 4-lane partial sums = 0 */
	vxorpd	%xmm5, %xmm5, %xmm5		/* scalar sum = 0 (empty rows write +0.0) */

	movq	(%rdx), %r10			/* r10 = rowptr[i] */
	movq	8(%rdx), %rax			/* rax = rowptr[i+1] */
	addq	$8, %rdx			/* advance rowptr cursor (8 B/row) */
	subq	%r10, %rax			/* rax = count = nnz of row i */
	movq	%rax, %r11
	shrq	$2, %r11			/* r11 = count / 4 (vector steps) */
	andq	$3, %rax			/* rax = count % 4 (tail elements) */

	testq	%r11, %r11
	je	.Lreduce

	.p2align	4
.Lvec:
	/* x[col[k..k+3]] gathered with 4 scalar loads + packing. */
	movq	(%rcx), %r10
	vmovsd	(%r9,%r10,8), %xmm1		/* x0 */
	movq	8(%rcx), %r10
	vmovsd	(%r9,%r10,8), %xmm2		/* x1 */
	vunpcklpd %xmm2, %xmm1, %xmm1		/* [x0 x1] */
	movq	16(%rcx), %r10
	vmovsd	(%r9,%r10,8), %xmm2		/* x2 */
	movq	24(%rcx), %r10
	vmovsd	(%r9,%r10,8), %xmm3		/* x3 */
	vunpcklpd %xmm3, %xmm2, %xmm2		/* [x2 x3] */
	vinsertf128 $1, %xmm2, %ymm1, %ymm1	/* [x0 x1 x2 x3] */

	vmovupd	(%r8), %ymm4			/* val[k..k+3] */
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$32, %rcx			/* 4 * 8 B per vector step */
	addq	$32, %r8
	decq	%r11
	jne	.Lvec

.Lreduce:
	/* fold the 4 lanes of ymm0 into the scalar row sum */
	vextractf128 $1, %ymm0, %xmm6		/* lanes 2,3 */
	vaddpd	%xmm6, %xmm0, %xmm6		/* [a0+a2 , a1+a3] */
	vunpckhpd %xmm6, %xmm6, %xmm7		/* xmm7[0] = a1+a3 */
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm7, %xmm5, %xmm5

	testq	%rax, %rax
	je	.Lstore

	.p2align	4
.Ltail:						/* 0..3 remaining elements */
	movq	(%rcx), %r10
	vmovsd	(%r8), %xmm6			/* val[k] */
	vmovsd	(%r9,%r10,8), %xmm7		/* x[col[k]] */
	vmulsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rax
	jne	.Ltail

.Lstore:
	vmovsd	%xmm5, (%rsi)			/* y[i] */
	addq	$8, %rsi			/* 8 B per row */
	decq	%rdi
	jne	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
