	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve arguments in registers that survive the inner loops. */
	movq	%rdi, %r15		/* ni */
	movq	%rsi, %rbx		/* nj */
	movq	%rdx, %rbp		/* nk */
	movq	%rcx, %r12		/* current row of C */
	movq	%r8,  %r13		/* current row of A */
	movq	%r9,  %r14		/* base of B */

	/* alpha remains in xmm0; broadcast beta to all four lanes. */
	vbroadcastsd	%xmm1, %ymm1
	xorl	%r8d, %r8d		/* i = 0 */

.Lrow_loop:
	/* Scale the current row of C by beta. */
	xorl	%edx, %edx		/* j = 0 */

.Lscale_vector_test:
	leaq	4(%rdx), %rcx
	cmpq	%rbx, %rcx
	jg	.Lscale_scalar_test

	vmovupd	(%r12,%rdx,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2
	vmovupd	%ymm2, (%r12,%rdx,8)
	addq	$4, %rdx
	jmp	.Lscale_vector_test

.Lscale_scalar_test:
	cmpq	%rbx, %rdx
	jge	.Lscale_done

	vmovsd	(%r12,%rdx,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm2
	vmovsd	%xmm2, (%r12,%rdx,8)
	incq	%rdx
	jmp	.Lscale_scalar_test

.Lscale_done:
	xorl	%r10d, %r10d		/* k = 0 */
	movq	%r14, %rax		/* current row of B */

.Lk_test:
	cmpq	%rbp, %r10
	jge	.Lrow_done

	/* xmm2 = alpha * A[i][k], then broadcast it for vector updates. */
	vmovsd	(%r13,%r10,8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%edx, %edx		/* j = 0 */

.Lupdate_vector_test:
	leaq	4(%rdx), %rcx
	cmpq	%rbx, %rcx
	jg	.Lupdate_scalar_test

	vmovupd	(%rax,%rdx,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm3
	vmovupd	(%r12,%rdx,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r12,%rdx,8)

	addq	$4, %rdx
	jmp	.Lupdate_vector_test

.Lupdate_scalar_test:
	cmpq	%rbx, %rdx
	jge	.Lk_done

	vmovsd	(%rax,%rdx,8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm3
	vmovsd	(%r12,%rdx,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r12,%rdx,8)

	incq	%rdx
	jmp	.Lupdate_scalar_test

.Lk_done:
	incq	%r10
	leaq	(%rax,%rbx,8), %rax	/* advance B by one row */
	jmp	.Lk_test

.Lrow_done:
	leaq	(%r12,%rbx,8), %r12	/* advance C by one row */
	leaq	(%r13,%rbp,8), %r13	/* advance A by one row */
	incq	%r8
	cmpq	%r15, %r8
	jl	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
