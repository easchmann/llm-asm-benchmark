/*
 * void trmm(long m, long n, double alpha,
 *           const double *A, double *B)
 *
 * Computes B = alpha * A^T * B, where A is unit lower triangular.
 *
 * For output row i:
 *   B[i,j] = alpha * (B[i,j] +
 *                     sum_{k=i+1}^{m-1} A[k,i] * B[k,j])
 *
 * Output rows are produced from top to bottom.  Thus, whenever row i is
 * computed, all rows k > i that it reads still contain their original values.
 */

	.text
	.globl trmm
	.type trmm, @function
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Integer arguments: m=rdi, n=rsi, A=rdx, B=rcx; alpha=xmm0. */
	movq	%rdi, %r12		/* r12 = m */
	movq	%rsi, %r13		/* r13 = n */
	movq	%rdx, %r14		/* r14 = A */
	movq	%rcx, %r15		/* r15 = B */

	movq	%rdi, %rbx
	shlq	$3, %rbx		/* rbx = A row stride, 8*m */
	movq	%rsi, %rbp
	shlq	$3, %rbp		/* rbp = B row stride, 8*n */

	/* Replicate alpha into all four lanes of ymm15. */
	vmovddup	%xmm0, %xmm15
	vinsertf128	$1, %xmm15, %ymm15, %ymm15

	xorl	%r8d, %r8d		/* r8 = i */
	movq	%r15, %r9		/* r9 = &B[i,0] */

.Lrow_loop:
	xorl	%r10d, %r10d		/* r10 = j */

.Lvector_test:
	movq	%r13, %rax
	subq	%r10, %rax		/* remaining columns */
	cmpq	$4, %rax
	jl	.Lscalar_test

	/* Process four columns at once. */
	leaq	(%r9,%r10,8), %rdx	/* rdx = &B[i,j] */
	vmovupd	(%rdx), %ymm1		/* accumulator = original B[i,j..j+3] */

	leaq	1(%r8), %rcx		/* k = i+1 */
	movq	%r12, %r11
	subq	%rcx, %r11		/* number of terms = m-(i+1) */
	jz	.Lvector_scale

	/* rax = &A[k,i] */
	movq	%rcx, %rax
	imulq	%rbx, %rax
	leaq	(%r14,%rax), %rax
	leaq	(%rax,%r8,8), %rax

	/* rsi = &B[k,j], initially with k=i+1 */
	leaq	(%rdx,%rbp), %rsi

.Lvector_k_loop:
	vbroadcastsd	(%rax), %ymm2
	vmovupd	(%rsi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	addq	%rbx, %rax		/* advance A to row k+1, same column */
	addq	%rbp, %rsi		/* advance B to row k+1 */
	decq	%r11
	jnz	.Lvector_k_loop

.Lvector_scale:
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx)
	addq	$4, %r10
	jmp	.Lvector_test

.Lscalar_test:
	cmpq	%r13, %r10
	jge	.Lrow_done

	/* Scalar tail, one column at a time. */
	leaq	(%r9,%r10,8), %rdx	/* rdx = &B[i,j] */
	vmovsd	(%rdx), %xmm1

	leaq	1(%r8), %rcx		/* k = i+1 */
	movq	%r12, %r11
	subq	%rcx, %r11
	jz	.Lscalar_scale

	/* rax = &A[k,i] */
	movq	%rcx, %rax
	imulq	%rbx, %rax
	leaq	(%r14,%rax), %rax
	leaq	(%rax,%r8,8), %rax

	/* rsi = &B[k,j] */
	leaq	(%rdx,%rbp), %rsi

.Lscalar_k_loop:
	vmovsd	(%rax), %xmm2
	vmulsd	(%rsi), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	addq	%rbx, %rax
	addq	%rbp, %rsi
	decq	%r11
	jnz	.Lscalar_k_loop

.Lscalar_scale:
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
	incq	%r10
	jmp	.Lscalar_test

.Lrow_done:
	incq	%r8
	addq	%rbp, %r9
	cmpq	%r12, %r8
	jne	.Lrow_loop

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size trmm, .-trmm
	.section .note.GNU-stack,"",@progbits
