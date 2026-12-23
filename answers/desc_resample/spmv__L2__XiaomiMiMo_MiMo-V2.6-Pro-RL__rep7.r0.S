/*
 * void spmv(long nrows, long ncols, const long *rowptr,
 *           const long *col, const double *val,
 *           const double *x, double *y)
 *
 * Computes y = M*x for a sparse matrix M in CSR format.
 *
 * System V AMD64 ABI:
 *   rdi=nrows  rsi=ncols  rdx=rowptr  rcx=col  r8=val  r9=x  8(%rsp)=y
 *
 * Implementation notes:
 *   - Each y[i] is a segmented dot product over the entries rowptr[i]..rowptr[i+1)-1.
 *   - The dot-product is computed with 4 independent scalar accumulators so that
 *     the mul/add dependency chain can overlap with the (random) x loads.
 *   - rows with >= 8 entries use an unrolled-by-4 kernel with software prefetching
 *     of the next block; rows with 1..7 entries use a small scalar kernel.
 *   - Only SSE2/AVX/AVX2 instructions are used (no AVX-512, no calls).
 */

	.text
	.globl	spmv
	.type	spmv, @function
	.p2align	5
spmv:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %rbp		/* rowptr base (advances 8 bytes/row) */
	movq	%rcx, %r13		/* col base                          */
	movq	%r8,  %r14		/* val base                          */
	movq	%r9,  %r15		/* x base                            */
	movq	56(%rsp), %rbx		/* y  (first argument on the stack)  */
	movq	%rdi, %r12		/* rows still to do                  */

	testq	%r12, %r12
	jle	.Ldone

.Lrow:
	/* four independent accumulators */
	vpxor	%xmm0, %xmm0, %xmm0
	vpxor	%xmm1, %xmm1, %xmm1
	vpxor	%xmm2, %xmm2, %xmm2
	vpxor	%xmm3, %xmm3, %xmm3

	movq	(%rbp), %rax		/* k_first = rowptr[i]   */
	movq	8(%rbp), %rcx		/* k_last  = rowptr[i+1] */
	addq	$8, %rbp

	leaq	(%r14, %rax, 8), %rsi	/* &val[k_first] */
	leaq	(%r13, %rax, 8), %rdi	/* &col[k_first] */
	subq	%rax, %rcx		/* nnz in this row */
	je	.Lrow_end		/* empty row -> y[i] = 0 */

	cmpq	$8, %rcx
	jb	.Ltail			/* short row: tiny scalar loop */

	.p2align	4
.Lfast:
	/* --- four updates per iteration ------------------------------- */
	movq	(%rdi), %r8
	vmovsd	(%rsi), %xmm4
	vmovsd	(%r15, %r8, 8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	movq	8(%rdi), %r8
	vmovsd	8(%rsi), %xmm4
	vmovsd	(%r15, %r8, 8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1

	movq	16(%rdi), %r8
	vmovsd	16(%rsi), %xmm4
	vmovsd	(%r15, %r8, 8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	movq	24(%rdi), %r8
	vmovsd	24(%rsi), %xmm4
	vmovsd	(%r15, %r8, 8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	/* the next four entries are guaranteed to lie inside this row */
	prefetcht0	32(%rsi)		/* next val block */
	prefetcht0	32(%rdi)		/* next col block */
	movq	32(%rdi), %r8
	prefetcht0	(%r15, %r8, 8)		/* x[col[k+4]]    */

	addq	$32, %rsi
	addq	$32, %rdi
	subq	$4, %rcx
	cmpq	$8, %rcx
	jae	.Lfast

.Ltail:
	/* --- one update at a time (0..7 entries left) ----------------- */
	movq	(%rdi), %r8
	vmovsd	(%rsi), %xmm4
	vmovsd	(%r15, %r8, 8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdi
	subq	$1, %rcx
	jne	.Ltail

.Lrow_end:
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx)		/* y[i] */
	addq	$8, %rbx
	subq	$1, %r12
	jne	.Lrow

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
