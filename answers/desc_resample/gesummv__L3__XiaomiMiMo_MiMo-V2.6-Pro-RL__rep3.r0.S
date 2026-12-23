/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * Computes for each i in [0, n):
 *   sA = sum_j A[i][j] * x[j];
 *   sB = sum_j B[i][j] * x[j];
 *   tmp[i] = y[i] = alpha * sA + beta * sB;
 *
 * The inner loop accumulates strictly in increasing j order (separate
 * multiply and add, i.e. SSE2 mulsd/addsd), so the results are identical
 * to the plain scalar C reference.  Column j is loaded once and shared by
 * the A and B accumulation; the multiplications are independent, so this
 * does not change any rounding.
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		/* rbx = n */
	testq	%rbx, %rbx
	jle	.Ldone

	leaq	(,%rbx,8), %r10		/* r10 = 8*n = bytes per row */

	movq	%rsi, %r12		/* r12 = pointer to current A row */
	movq	%rdx, %r13		/* r13 = pointer to current B row */
	movq	%rcx, %rbp		/* rbp = pointer to current tmp[i] */
	movq	%r8,  %r14		/* r14 = x (base) */
	movq	%r9,  %r15		/* r15 = pointer to current y[i] */

	movq	%rbx, %rdi		/* rdi = rows remaining */

.Lrow:
	xorq	%rax, %rax		/* j = 0 */
	xorpd	%xmm2, %xmm2		/* sA = 0.0 */
	xorpd	%xmm3, %xmm3		/* sB = 0.0 */

.Lcol:
	movsd	(%r14,%rax,8), %xmm5	/* x[j] */
	movsd	(%r12,%rax,8), %xmm4	/* A[i][j] */
	mulsd	%xmm5, %xmm4		/* A[i][j] * x[j] */
	addsd	%xmm4, %xmm2		/* sA += ...                    (in j order) */
	movsd	(%r13,%rax,8), %xmm4	/* B[i][j] */
	mulsd	%xmm5, %xmm4		/* B[i][j] * x[j] */
	addsd	%xmm4, %xmm3		/* sB += ...                    (in j order) */
	incq	%rax
	cmpq	%rbx, %rax
	jl	.Lcol

	mulsd	%xmm0, %xmm2		/* alpha * sA */
	mulsd	%xmm1, %xmm3		/* beta  * sB */
	addsd	%xmm3, %xmm2

	movsd	%xmm2, (%rbp)		/* tmp[i] = result (scratch) */
	movsd	%xmm2, (%r15)		/* y[i]   = result */

	addq	$8, %rbp		/* next tmp[i] */
	addq	$8, %r15		/* next y[i]   */
	addq	%r10, %r12		/* next A row  */
	addq	%r10, %r13		/* next B row  */

	decq	%rdi
	jnz	.Lrow

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
