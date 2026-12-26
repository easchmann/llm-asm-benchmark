	.text
	.globl	tri_left_apply
	.type	tri_left_apply, @function

/*
 * void tri_left_apply(double *X, long cols, const double *L,
 *                     double factor, long dim)
 *
 * For each output row i:
 *   X[i,j] = factor * (X[i,j] +
 *             sum_{k=i+1}^{dim-1} L[k,i] * X[k,j])
 *
 * Rows are processed in increasing order so that every X[k,j] read
 * by the dot product still contains its original input value.
 *
 * Arguments:
 *   rdi  = X
 *   rsi  = cols
 *   rdx  = L
 *   xmm0 = factor
 *   rcx  = dim
 */
tri_left_apply:
	movq	%rdi, %r8		/* r8 = current X column base */
	movq	%rsi, %r9		/* r9 = columns remaining */

.Lcolumn_loop:
	xorl	%r10d, %r10d		/* r10 = output row i */
	movq	%rdx, %rax		/* rax = base of L column i */

.Lrow_loop:
	movsd	(%r8,%r10,8), %xmm1	/* sum = X[i,j] (unit diagonal) */
	leaq	1(%r10), %r11		/* r11 = k = i + 1 */

.Ldot_test:
	cmpq	%rcx, %r11
	jge	.Ldot_done

	movsd	(%rax,%r11,8), %xmm2	/* L[k,i] */
	mulsd	(%r8,%r11,8), %xmm2	/* L[k,i] * X[k,j] */
	addsd	%xmm2, %xmm1
	incq	%r11
	jmp	.Ldot_test

.Ldot_done:
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r8,%r10,8)

	incq	%r10
	leaq	(%rax,%rcx,8), %rax	/* next column of L */
	cmpq	%rcx, %r10
	jl	.Lrow_loop

	leaq	(%r8,%rcx,8), %r8	/* next column of X */
	decq	%r9
	jnz	.Lcolumn_loop

	ret
	.size	tri_left_apply, .-tri_left_apply

	.section	.note.GNU-stack,"",@progbits
