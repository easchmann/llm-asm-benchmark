	.text
	.globl	gemm
	.type	gemm, @function

/*
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V arguments:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 *
 * Each C row is first multiplied by beta.  The product is then
 * accumulated as rank-one updates:
 *
 *   C[i,:] += (alpha * A[i,k]) * B[k,:]
 *
 * Four consecutive double-precision columns are processed per vector.
 */
gemm:
	pushq	%r12
	pushq	%r13
	pushq	%r14

	/* Broadcast beta; its scalar form remains available in xmm1. */
	vbroadcastsd	%xmm1, %ymm1

	leaq	(,%rsi,8), %r12		/* nj * 8: C and B row strides */
	leaq	(,%rdx,8), %r13		/* nk * 8: A row stride */
	movq	%rsi, %r14
	andq	$-4, %r14		/* nj rounded down to a multiple of 4 */

.Lrow_loop:
	/* Scale the current C row by beta. */
	xorl	%eax, %eax		/* j */

.Lscale_vector:
	cmpq	%r14, %rax
	jge	.Lscale_tail

	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lscale_vector

.Lscale_tail:
	cmpq	%rsi, %rax
	jge	.Lscale_done

	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lscale_tail

.Lscale_done:
	xorl	%r10d, %r10d		/* k */
	movq	%r9, %r11		/* pointer to B[k,0] */

.Lk_loop:
	/* ymm2/xmm2 = alpha * A[i,k], broadcast to four lanes. */
	vmulsd	(%r8,%r10,8), %xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax		/* j */

.Lupdate_vector:
	cmpq	%r14, %rax
	jge	.Lupdate_tail

	vmovupd	(%r11,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lupdate_vector

.Lupdate_tail:
	cmpq	%rsi, %rax
	jge	.Lupdate_done

	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rcx,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lupdate_tail

.Lupdate_done:
	incq	%r10
	addq	%r12, %r11		/* advance to the next B row */
	cmpq	%rdx, %r10
	jl	.Lk_loop

	addq	%r13, %r8		/* advance to the next A row */
	addq	%r12, %rcx		/* advance to the next C row */
	decq	%rdi
	jnz	.Lrow_loop

	vzeroupper

	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
