/* cholesky: long cholesky(long n, double *A) */
	.text
	.globl cholesky
	.type cholesky, @function

cholesky:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%rdi, %r15		/* n */
	movq	%rsi, %r14		/* A */

	/* loop k from 0 to n-1 */
	xorl	%r12d, %r12d		/* k = 0 */
.Lk_loop:
	cmpl	%r15d, %r12d
	jge	.Ldone_ok

	/* compute A[k*n + k] */
	movq	%r12, %rax
	imulq	%r15, %rax
	leaq	(%r14,%rax,8), %r13	/* A + k*n + k */

	movsd	(%r13), %xmm0		/* s = A[k][k] */
	/* subtract sum_{t=0}^{k-1} L[k][t]^2 */
	testl	%r12d, %r12d
	je	.Lcheck_pos

	xorl	%ebx, %ebx		/* t = 0 */
	xorpd	%xmm1, %xmm1		/* acc = 0 */
.Linner_sum:
	movq	%r12, %rax
	imulq	%r15, %rax
	addq	%rbx, %rax
	movsd	(%r14,%rax,8), %xmm2	/* L[k][t] */
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	incl	%ebx
	cmpl	%r12d, %ebx
	jl	.Linner_sum

	subsd	%xmm1, %xmm0
.Lcheck_pos:
	/* if s <= 0 -> fail (k+1) */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	.Lfail

	/* L[k][k] = sqrt(s) */
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%r13)

	/* if k == n-1, done */
	leal	1(%r12), %eax
	cmpl	%r15d, %eax
	jge	.Ldone_ok

	/* for i = k+1 .. n-1 */
	leal	1(%r12), %ebx		/* i = k+1 */
.Li_loop:
	cmpl	%r15d, %ebx
	jge	.Lnext_k

	/* compute sum_{t=0}^{k-1} L[i][t] * L[k][t] */
	xorl	%ecx, %ecx		/* t = 0 */
	xorpd	%xmm2, %xmm2		/* acc */
.Lj_sum:
	movq	%rbx, %rax
	imulq	%r15, %rax
	addq	%rcx, %rax
	movsd	(%r14,%rax,8), %xmm3	/* L[i][t] */

	movq	%r12, %rax
	imulq	%r15, %rax
	addq	%rcx, %rax
	movsd	(%r14,%rax,8), %xmm4	/* L[k][t] */

	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lj_sum

	/* L[i][k] = (A[i][k] - sum) / L[k][k] */
	movq	%rbx, %rax
	imulq	%r15, %rax
	addq	%r12, %rax
	movsd	(%r14,%rax,8), %xmm3	/* A[i][k] */
	subsd	%xmm2, %xmm3
	movsd	(%r13), %xmm4		/* L[k][k] */
	divsd	%xmm4, %xmm3
	movsd	%xmm3, (%r14,%rax,8)

	incl	%ebx
	jmp	.Li_loop

.Lnext_k:
	incl	%r12d
	jmp	.Lk_loop

.Lfail:
	/* return k+1 */
	movl	%r12d, %eax
	incl	%eax
	jmp	.Lexit

.Ldone_ok:
	xorl	%eax, %eax

.Lexit:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size cholesky, .-cholesky
