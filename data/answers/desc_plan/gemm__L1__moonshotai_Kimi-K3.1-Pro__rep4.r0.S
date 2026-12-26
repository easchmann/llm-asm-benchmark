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

	/* Preserve arguments and set up row pointers and strides. */
	movq	%rcx, %r12		/* current C row */
	movq	%r8, %r13		/* current A element */
	movq	%r9, %r14		/* B base pointer */
	movq	%rsi, %r15		/* nj */
	leaq	(, %rsi, 8), %rbp	/* nj * 8 */
	movq	%rdx, %rbx		/* nk */

	vbroadcastsd	%xmm1, %ymm4	/* four copies of beta */

.Louter_loop:
	/* Scale the current C row by beta. */
	movq	%r12, %r9
	movq	%r15, %rsi

.Lscale_vector:
	cmpq	$4, %rsi
	jb	.Lscale_scalar
	vmovupd	(%r9), %ymm6
	vmulpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, (%r9)
	addq	$32, %r9
	subq	$4, %rsi
	jmp	.Lscale_vector

.Lscale_scalar:
	testq	%rsi, %rsi
	je	.Lscale_done
	vmovsd	(%r9), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vmovsd	%xmm6, (%r9)
	addq	$8, %r9
	decq	%rsi
	jmp	.Lscale_scalar

.Lscale_done:
	/* Restart B and the k count for this row of C. */
	movq	%r14, %r8
	movq	%rbx, %r10

.Lk_loop:
	/* t = alpha * A[i][k], retained in scalar and vector form. */
	vmovsd	(%r13), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd	%xmm2, %ymm3

	movq	%r12, %r9
	movq	%r15, %rsi

.Lj_vector:
	cmpq	$4, %rsi
	jb	.Lj_scalar
	vmovupd	(%r8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vmovupd	(%r9), %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%r9)
	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %rsi
	jmp	.Lj_vector

.Lj_scalar:
	testq	%rsi, %rsi
	je	.Lj_done
	vmovsd	(%r8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	(%r9), %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rsi
	jmp	.Lj_scalar

.Lj_done:
	/* R8 already points to the next row of B. */
	addq	$8, %r13
	decq	%r10
	jne	.Lk_loop

	addq	%rbp, %r12
	decq	%rdi
	jne	.Louter_loop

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
