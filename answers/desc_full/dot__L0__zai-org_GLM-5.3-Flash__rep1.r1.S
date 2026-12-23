/* call-id: 598792 */
/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = x, rdx = y, result in xmm0.
 *
 * Strategy:
 *   The reference loop accumulates in strict index order:
 *       s += x[i] * y[i];
 *   To reproduce the exact same rounding sequence, we keep a
 *   single accumulator and add each product to it in ascending
 *   index order. The loop is unrolled 4x for speed but the
 *   accumulation order is unchanged (all addsd go to xmm0 in
 *   order i, i+1, i+2, i+3). Remaining n % 4 elements (if any)
 *   are handled one at a time in the same order.
 */
	.text
	.globl dot
	.type dot, @function
dot:
	xorpd	%xmm0, %xmm0		/* s = 0.0 */

	xorl	%eax, %eax		/* i = 0 */
	movq	%rdi, %r8
	subq	$4, %r8			/* r8 = n - 4 */
	jl	.Ltail			/* n < 4: no full block */

.Lloop4:
	movsd	(%rsi,%rax,8), %xmm1
	mulsd	(%rdx,%rax,8), %xmm1
	addsd	%xmm1, %xmm0		/* s += x[i+0]*y[i+0] */

	movsd	8(%rsi,%rax,8), %xmm1
	mulsd	8(%rdx,%rax,8), %xmm1
	addsd	%xmm1, %xmm0		/* s += x[i+1]*y[i+1] */

	movsd	16(%rsi,%rax,8), %xmm1
	mulsd	16(%rdx,%rax,8), %xmm1
	addsd	%xmm1, %xmm0		/* s += x[i+2]*y[i+2] */

	movsd	24(%rsi,%rax,8), %xmm1
	mulsd	24(%rdx,%rax,8), %xmm1
	addsd	%xmm1, %xmm0		/* s += x[i+3]*y[i+3] */

	addq	$4, %rax		/* i += 4 */
	cmpq	%r8, %rax		/* while (i <= n - 4) */
	jbe	.Lloop4

.Ltail:
	/* handle remaining n - i elements individually, in order */
	cmpq	%rdi, %rax
	jae	.Ldone
.Ltail_loop:
	movsd	(%rsi,%rax,8), %xmm1
	mulsd	(%rdx,%rax,8), %xmm1
	addsd	%xmm1, %xmm0		/* s += x[i]*y[i] */
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ltail_loop

.Ldone:
	ret
	.size dot, .-dot
