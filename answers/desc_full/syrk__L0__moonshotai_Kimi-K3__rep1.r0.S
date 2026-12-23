/* void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V AMD64:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * Only the lower triangle of C (j <= i) is updated.
 *
 * Strategy: for each row i and each j <= i compute
 *      acc = C[i][j] * beta;
 *      for (k = 0; k < m; k++) acc += (alpha * A[i][k]) * A[j][k];
 *      C[i][j] = acc;
 * which performs exactly the same floating-point operations in the same
 * order per element as the reference code.  The j loop is unrolled by 4
 * (four independent accumulator chains) for ILP; the k accumulation order
 * is untouched.  Rows of A are accessed contiguously.
 */

	.text
	.globl	syrk
	.type	syrk, @function
	.p2align	4
syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r12
	shlq	$3, %r12			/* r12 = 8*m, row stride of A (bytes) */
	movq	%rdi, %r13
	shlq	$3, %r13			/* r13 = 8*n, row stride of C (bytes) */

	movq	%rcx, %r11			/* r11 = &A[i][0] */
	movq	%rdx, %rbx			/* rbx = &C[i][0] */
	xorq	%r8, %r8			/* i = 0 */

.Li_loop:
	leaq	-2(%r8), %r14			/* j-groups of 4 run while j < i-2
						   (i.e. while j+3 <= i) */
	xorq	%r9, %r9			/* j = 0 */
	movq	%rcx, %rax			/* rax = &A[j][0] */

.Lgrp4_test:
	cmpq	%r14, %r9
	jge	.Ltail_test

	/* row pointers for A[j+1], A[j+2], A[j+3] */
	leaq	(%rax,%r12), %rdx
	leaq	(%rax,%r12,2), %r15
	leaq	(%rdx,%r12,2), %rbp		/* rax + 3*m*8 */

	/* acc = C[i][j..j+3] * beta (contiguous in the C row) */
	movsd	(%rbx,%r9,8), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	8(%rbx,%r9,8), %xmm3
	mulsd	%xmm1, %xmm3
	movsd	16(%rbx,%r9,8), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	24(%rbx,%r9,8), %xmm5
	mulsd	%xmm1, %xmm5

	xorq	%r10, %r10			/* k = 0 (m >= 1, so loop runs) */
.Lgrp4_k:
	movsd	(%r11,%r10,8), %xmm6
	mulsd	%xmm0, %xmm6			/* t = alpha * A[i][k] */

	movsd	(%rax,%r10,8), %xmm7
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm2			/* acc0 += t * A[j][k]   */

	movsd	(%rdx,%r10,8), %xmm8
	mulsd	%xmm6, %xmm8
	addsd	%xmm8, %xmm3			/* acc1 += t * A[j+1][k] */

	movsd	(%r15,%r10,8), %xmm9
	mulsd	%xmm6, %xmm9
	addsd	%xmm9, %xmm4			/* acc2 += t * A[j+2][k] */

	movsd	(%rbp,%r10,8), %xmm10
	mulsd	%xmm6, %xmm10
	addsd	%xmm10, %xmm5			/* acc3 += t * A[j+3][k] */

	incq	%r10
	cmpq	%rsi, %r10
	jl	.Lgrp4_k

	movsd	%xmm2, (%rbx,%r9,8)
	movsd	%xmm3, 8(%rbx,%r9,8)
	movsd	%xmm4, 16(%rbx,%r9,8)
	movsd	%xmm5, 24(%rbx,%r9,8)

	addq	$4, %r9
	leaq	(%rax,%r12,4), %rax		/* advance 4 rows of A */
	jmp	.Lgrp4_test

	/* remaining 1..4 columns with j <= i */
.Ltail_test:
	cmpq	%r8, %r9
	jg	.Lrow_done

	movsd	(%rbx,%r9,8), %xmm2
	mulsd	%xmm1, %xmm2			/* acc = C[i][j] * beta */

	xorq	%r10, %r10
.Ltail_k:
	movsd	(%r11,%r10,8), %xmm6
	mulsd	%xmm0, %xmm6
	movsd	(%rax,%r10,8), %xmm7
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm2			/* acc += (alpha*A[i][k]) * A[j][k] */
	incq	%r10
	cmpq	%rsi, %r10
	jl	.Ltail_k

	movsd	%xmm2, (%rbx,%r9,8)

	incq	%r9
	addq	%r12, %rax			/* next row of A */
	jmp	.Ltail_test

.Lrow_done:
	incq	%r8
	addq	%r12, %r11			/* next row of A */
	addq	%r13, %rbx			/* next row of C */
	cmpq	%rdi, %r8
	jl	.Li_loop

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
