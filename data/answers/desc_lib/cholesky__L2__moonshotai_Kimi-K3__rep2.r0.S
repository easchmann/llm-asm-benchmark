/* long cholesky(long n, double *A)
 *
 * Cholesky decomposition A = L L^T (lower triangle, row-major).
 *   rdi = n, rsi = A
 * Returns 0 on success, k+1 if the leading (k+1)x(k+1) submatrix
 * is not positive definite.
 *
 * Scalar SSE2 implementation; the reduction loops are performed in
 * the same left-to-right order as the straightforward C algorithm.
 */
	.text
	.p2align	4
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = n              */
	movq	%rsi, %r13		/* r13 = A              */

	xorl	%ebx, %ebx		/* k = 0                */
.Lk_loop:
	cmpq	%r12, %rbx
	jge	.Lsuccess

	/* r15 = &A[k*n] (row k base) */
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %r15

	/* ----- compute row k entries j = 0 .. k-1 ----- */
	xorl	%r14d, %r14d		/* j = 0                */
.Lj_loop:
	cmpq	%rbx, %r14
	jge	.Ldiag

	/* rdx = &A[j*n] (row j base) */
	movq	%r14, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %rdx

	/* s = A[k][j] */
	movsd	(%r15,%r14,8), %xmm0

	/* s -= sum_{l=0}^{j-1} L[k][l] * L[j][l] */
	xorl	%ecx, %ecx		/* l = 0                */
.Ll_loop:
	cmpq	%r14, %rcx
	jge	.Ll_done
	movsd	(%r15,%rcx,8), %xmm1
	mulsd	(%rdx,%rcx,8), %xmm1
	subsd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Ll_loop
.Ll_done:
	/* A[k][j] = s / L[j][j] */
	movsd	(%rdx,%r14,8), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, (%r15,%r14,8)

	incq	%r14
	jmp	.Lj_loop

	/* ----- diagonal element k ----- */
.Ldiag:
	/* s = A[k][k] */
	movsd	(%r15,%rbx,8), %xmm0

	/* s -= sum_{l=0}^{k-1} L[k][l]^2 */
	xorl	%ecx, %ecx		/* l = 0                */
.Ld_loop:
	cmpq	%rbx, %rcx
	jge	.Ld_done
	movsd	(%r15,%rcx,8), %xmm1
	mulsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Ld_loop
.Ld_done:
	/* if (s <= 0) not positive definite */
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0		/* flags from s vs 0.0  */
	jbe	.Lfail			/* s <= 0 (or NaN case) */

	sqrtsd	%xmm0, %xmm0		/* L[k][k] = sqrt(s)    */
	movsd	%xmm0, (%r15,%rbx,8)

	incq	%rbx
	jmp	.Lk_loop

.Lfail:
	leaq	1(%rbx), %rax		/* return k + 1         */
	jmp	.Lout

.Lsuccess:
	xorl	%eax, %eax		/* return 0             */

.Lout:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	cholesky, .-cholesky

	.section	.note.GNU-stack,"",@progbits
