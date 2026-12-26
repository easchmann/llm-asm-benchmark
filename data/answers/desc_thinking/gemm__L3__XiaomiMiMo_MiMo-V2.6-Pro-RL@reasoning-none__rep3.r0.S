/*
 * gemm: C := alpha * (A * B) + beta * C
 *   A: ni x nk  (row-major)
 *   B: nk x nj  (row-major)
 *   C: ni x nj  (row-major, input and output)
 *
 * System V AMD64 ABI arg regs:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 */
	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp		/* rsp = rbp - 72 */

	/* Spill scalars / precompute row strides (all below saved regs). */
	movsd	%xmm0, -48(%rbp)	/* alpha */
	movsd	%xmm1, -56(%rbp)	/* beta  */

	/* nj*8 : stride used to step a row of B (k-step) and a row of C (i-step) */
	movq	%rsi, %rax
	shlq	$3, %rax
	movq	%rax, -64(%rbp)

	/* nk*8 : stride used to step a row of A (i-step) */
	movq	%rdx, %rax
	shlq	$3, %rax
	movq	%rax, -72(%rbp)		/* nk*8 */

	movq	%rdi, %r15		/* r15 = ni (i-loop remaining) */
	movq	%rsi, %r14		/* r14 = nj (j-loop bound) */
	movq	%rdx, %r13		/* r13 = nk (k-loop bound) */
	movq	%rcx, %r12		/* r12 = curC_row, starting at C */
	movq	%r8,  %rbx		/* rbx = curA_row, starting at A */
	movq	%r9,  %r10		/* r10 = B base */

.Li:
	testq	%r15, %r15
	jz	.Ldone

	xorl	%esi, %esi		/* j = 0 */
	movq	%r12, %rcx		/* curC = curC_row  (&C[i][0]) */

.Lj:
	cmpq	%r14, %rsi
	jge	.Lnext_i

	/* Dot product: sum_k A[i][k] * B[k][j] */
	movq	%rbx, %rdx		/* rdx = &A[i][0] (error: actually &A[i][k]) */
	leaq	(%r10,%rsi,8), %rdi	/* rdi = &B[0][j]  */
	xorpd	%xmm2, %xmm2		/* accumulator = 0 */
	movq	%r13, %rax		/* rax = nk (k remaining) */

.Lk:
	testq	%rax, %rax
	jz	.Lk_done
	movsd	(%rdx), %xmm0		/* A[i][k] */
	movsd	(%rdi), %xmm1		/* B[k][j] */
	mulsd	%xmm1, %xmm0		/* A*B      */
	addsd	%xmm0, %xmm2		/* accumulate */
	addq	$8, %rdx		/* advance A element (k+1) */
	addq	-64(%rbp), %rdi		/* advance B to next row: += nj*8 */
	decq	%rax			/* k-- (loop over k) */
	jmp	.Lk

.Lk_done:
	movsd	(%rcx), %xmm1		/* C[i][j] */
	mulsd	-56(%rbp), %xmm1	/* beta * C[i][j]  */
	mulsd	-48(%rbp), %xmm2	/* alpha * (A*B)   */
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rcx)		/* store result    */

	addq	$8, %rcx		/* curC -> &C[i][j+1] */
	incq	%rsi			/* j++ */
	jmp	.Lj

.Lnext_i:
	addq	-72(%rbp), %rbx		/* curA_row += nk*8 */
	addq	-64(%rbp), %r12		/* curC_row += nj*8 */
	decq	%r15			/* i-- */
	jmp	.Li

.Ldone:
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size gemm, .-gemm
