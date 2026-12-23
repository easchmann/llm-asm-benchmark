	.file	"spmv.s"

	.text
	.globl	spmv
	.type	spmv, @function

/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * CSR sparse matrix - dense vector product.
 *
 * x86-64 System V AMD64 calling convention on entry:
 *   rdi = nrows , rsi = ncols , rdx = rowptr , rcx = col ,
 *   r8  = val   , r9  = x     , 8(%rsp) = y
 *
 * y[i] = sum_{k = rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 */
spmv:
	movq	8(%rsp), %r11		/* r11 = y (walking pointer) */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r15

	movq	%rcx, %rsi		/* rsi = col (base) */
	testq	%rdi, %rdi		/* nothing to do */
	jz	.Ldone

	.p2align 4
.Lrow:
	movq	(%rdx), %rax		/* start = rowptr[i]   */
	movq	8(%rdx), %r10		/* end   = rowptr[i+1] */
	addq	$8, %rdx		/* rdx = &rowptr[i+1]  */
	subq	%rax, %r10		/* count = end - start (0 for empty rows) */
	leaq	(%rsi,%rax,8), %r12	/* pcol = &col[start]  */
	leaq	(%r8,%rax,8), %r13	/* pval = &val[start]  */

	pxor	%xmm0, %xmm0
	pxor	%xmm1, %xmm1
	pxor	%xmm2, %xmm2
	pxor	%xmm3, %xmm3
	pxor	%xmm4, %xmm4
	pxor	%xmm5, %xmm5
	pxor	%xmm6, %xmm6
	pxor	%xmm7, %xmm7

	cmpq	$8, %r10
	jb	.Ltail

	.p2align 4
.Lbig:
				/* ---- entries 0..3 ---- */
	movq	(%r12), %rax
	movq	8(%r12), %rcx
	movq	16(%r12), %rbx
	movq	24(%r12), %r15

	movsd	(%r13), %xmm8
	movsd	8(%r13), %xmm9
	movsd	16(%r13), %xmm10
	movsd	24(%r13), %xmm11

	mulsd	(%r9,%rax,8), %xmm8
	mulsd	(%r9,%rcx,8), %xmm9
	mulsd	(%r9,%rbx,8), %xmm10
	mulsd	(%r9,%r15,8), %xmm11

	addsd	%xmm8, %xmm0
	addsd	%xmm9, %xmm1
	addsd	%xmm10, %xmm2
	addsd	%xmm11, %xmm3

				/* ---- entries 4..7 ---- */
	movq	32(%r12), %rax
	movq	40(%r12), %rcx
	movq	48(%r12), %rbx
	movq	56(%r12), %r15

	movsd	32(%r13), %xmm8
	movsd	40(%r13), %xmm9
	movsd	48(%r13), %xmm10
	movsd	56(%r13), %xmm11

	mulsd	(%r9,%rax,8), %xmm8
	mulsd	(%r9,%rcx,8), %xmm9
	mulsd	(%r9,%rbx,8), %xmm10
	mulsd	(%r9,%r15,8), %xmm11

	addsd	%xmm8, %xmm4
	addsd	%xmm9, %xmm5
	addsd	%xmm10, %xmm6
	addsd	%xmm11, %xmm7

	addq	$64, %r12
	addq	$64, %r13
	subq	$8, %r10
	cmpq	$8, %r10
	jae	.Lbig

.Ltail:
	testq	%r10, %r10
	jz	.Lreduce
.Ltailloop:
	movq	(%r12), %rax
	movsd	(%r13), %xmm8
	mulsd	(%r9,%rax,8), %xmm8
	addsd	%xmm8, %xmm0
	addq	$8, %r12
	addq	$8, %r13
	decq	%r10
	jnz	.Ltailloop

.Lreduce:
	addsd	%xmm4, %xmm0
	addsd	%xmm5, %xmm1
	addsd	%xmm6, %xmm2
	addsd	%xmm7, %xmm3
	addsd	%xmm1, %xmm0
	addsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0

	movsd	%xmm0, (%r11)		/* y[i] = sum */
	addq	$8, %r11		/* y++ */
	decq	%rdi			/* nrows-- */
	jnz	.Lrow

.Ldone:
	popq	%r15
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
