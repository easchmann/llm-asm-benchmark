/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * CSR SpMV:  y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * System V AMD64 ABI:
 *   nrows -> rdi, ncols -> rsi, rowptr -> rdx, col -> rcx,
 *   val   -> r8,  x -> r9,  y -> 8(%rsp)
 *
 * Inner-loop strategy:
 *   - rows with >= 4 nonzeros are processed 4 nonzeros at a time:
 *       * 4 column indices are read, the corresponding x values are loaded
 *         scalar (they are scattered) and packed into one ymm register,
 *       * 4 values are loaded with one 256-bit load,
 *       * a vector multiply + vector accumulate keeps 4 partial sums,
 *     a scalar loop folds the (0..3) remaining terms into lane 0,
 *     and the 4 lanes are finally reduced horizontally.
 *   - rows with 0..3 nonzeros use a simple scalar loop (goes straight to
 *     the store, since lanes 1..3 of the accumulator hold zeroes).
 */

	.text
	.globl	spmv
	.p2align	4
	.type	spmv, @function
spmv:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %r14		/* r14 = rowptr (invariant) */
	movq	%rcx, %r13		/* r13 = col    (invariant) */
	movq	%r8,  %r12		/* r12 = val    (invariant) */
	movq	%r9,  %rbx		/* rbx = x      (invariant) */
	movq	%rdi, %r10		/* r10 = nrows  (invariant) */
	movq	56(%rsp), %r15		/* r15 = y      (invariant: y is 7th arg) */

	xorq	%r11, %r11		/* r11 = i = 0 */

	.p2align	4
.Lrow:
	movq	(%r14,%r11,8), %rax	/* kstart = rowptr[i]   */
	movq	8(%r14,%r11,8), %rcx	/* kend   = rowptr[i+1] */

	leaq	(%r13,%rax,8), %rdi	/* rdi = &col[kstart] (cursor)  */
	leaq	(%r12,%rax,8), %rsi	/* rsi = &val[kstart] (cursor)  */
	leaq	(%r13,%rcx,8), %r8	/* r8  = &col[kend]   (row end) */

	vxorpd	%xmm0, %xmm0, %xmm0	/* 4 partial sums in ymm0 lanes */

	movq	%r8, %rdx
	subq	%rdi, %rdx		/* bytes occupied by the row    */
	andq	$-32, %rdx		/* keep whole groups of 4 dwords*/
	leaq	(%rdi,%rdx), %rdx	/* rdx = end of the 4-wide loop */

	cmpq	%rdx, %rdi
	jae	.Lsmall			/* fewer than 4 nonzeros        */

	/* ---- 4 nonzeros per iteration, 4 partial sums in ymm0 ---- */
	.p2align	4
.Lwide:
	vmovupd	(%rsi), %ymm2		/* val[k..k+3]                  */
	movq	(%rdi), %rax		/* col[k+0]                     */
	movq	8(%rdi), %rcx		/* col[k+1]                     */
	movq	16(%rdi), %rbp		/* col[k+2]                     */
	movq	24(%rdi), %r9		/* col[k+3]                     */
	vmovsd	(%rbx,%rax,8), %xmm4	/* x[col[k+0]]                  */
	vmovsd	(%rbx,%rcx,8), %xmm5	/* x[col[k+1]]                  */
	vmovsd	(%rbx,%rbp,8), %xmm6	/* x[col[k+2]]                  */
	vmovsd	(%rbx,%r9,8), %xmm7	/* x[col[k+3]]                  */
	vunpcklpd %xmm5, %xmm4, %xmm4	/* [x0,x1]                      */
	vunpcklpd %xmm7, %xmm6, %xmm6	/* [x2,x3]                      */
	vinsertf128 $1, %xmm6, %ymm4, %ymm4	/* [x0,x1,x2,x3]        */
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rdi
	addq	$32, %rsi
	cmpq	%rdx, %rdi
	jb	.Lwide

	/* ---- 0..3 leftover terms: folded into lane 0 ---- */
	cmpq	%r8, %rdi
	jae	.Lsum

	.p2align	4
.Ltail:
	vmovsd	(%rsi), %xmm1
	movq	(%rdi), %rax
	addq	$8, %rsi
	addq	$8, %rdi
	vmulsd	(%rbx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	cmpq	%r8, %rdi
	jb	.Ltail

	/* ---- horizontal reduction of the 4 partial sums ---- */
.Lsum:
	vextractf128 $1, %ymm0, %xmm1	/* xmm1 = [p2,p3]              */
	vaddpd	%xmm1, %xmm0, %xmm0	/* [p0+p2, p1+p3]              */
	vunpckhpd %xmm0, %xmm0, %xmm1	/* [p1+p3, p1+p3]              */
	vaddsd	%xmm1, %xmm0, %xmm0	/* total                       */
	jmp	.Lstore

	/* ---- short rows: 0..3 nonzeros, scalar accumulation ---- */
	.p2align	4
.Lsmall:
	cmpq	%r8, %rdi
	jae	.Lstore			/* empty row: y[i] = 0.0       */

	.p2align	4
.Lsmall_loop:
	vmovsd	(%rsi), %xmm1
	movq	(%rdi), %rax
	addq	$8, %rsi
	addq	$8, %rdi
	vmulsd	(%rbx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	cmpq	%r8, %rdi
	jb	.Lsmall_loop

	/* ---- row done ---- */
.Lstore:
	vmovsd	%xmm0, (%r15)
	addq	$8, %r15
	incq	%r11
	cmpq	%r10, %r11
	jb	.Lrow

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
