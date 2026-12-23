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

	/* Preserve the dimensions and set up the row bases. */
	movq	%rdi, %r12		/* rows remaining: ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* current C row */
	movq	%r8, %rbx		/* next A element */
	movq	%r9, %rbp		/* original B base */

	/* rdi = largest multiple of four not exceeding nj. */
	movq	%rsi, %rdi
	andq	$-4, %rdi

	/* rsi = row size in bytes for both B and C. */
	shlq	$3, %rsi

	/* Keep scalar alpha in xmm0 and broadcast beta into ymm2. */
	vbroadcastsd	%xmm1, %ymm2

.Lrow_loop:
	movq	%r15, %r9		/* walking C pointer */
	leaq	(%r15,%rdi,8), %r11	/* end of vector columns */
	leaq	(%r15,%rsi), %rcx	/* end of the complete C row */

	/* Scale C[i, :] by beta, four elements at a time. */
	cmpq	%r11, %r9
	jae	.Lscale_tail

.Lscale_vector_loop:
	vmovupd	(%r9), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%r9)
	addq	$32, %r9
	cmpq	%r11, %r9
	jb	.Lscale_vector_loop

.Lscale_tail:
	cmpq	%rcx, %r9
	jae	.Lrow_scaled

.Lscale_scalar_loop:
	vmovsd	(%r9), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9)
	addq	$8, %r9
	cmpq	%rcx, %r9
	jb	.Lscale_scalar_loop

.Lrow_scaled:
	movq	%r14, %rdx		/* k remaining */
	movq	%rbp, %r8		/* current B row */

.Lk_loop:
	/* xmm3 = alpha * A[i,k], then broadcast it to all four lanes. */
	vmulsd	(%rbx), %xmm0, %xmm3
	addq	$8, %rbx
	vbroadcastsd	%xmm3, %ymm3

	movq	%r15, %r9		/* restart C at column zero */
	movq	%r8, %r10		/* restart B at column zero */

	/* C[i,j:j+4] += a * B[k,j:j+4]. */
	cmpq	%r11, %r9
	jae	.Lupdate_tail

.Lupdate_vector_loop:
	vmovupd	(%r10), %ymm4
	vmovupd	(%r9), %ymm5
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r9)
	addq	$32, %r9
	addq	$32, %r10
	cmpq	%r11, %r9
	jb	.Lupdate_vector_loop

.Lupdate_tail:
	cmpq	%rcx, %r9
	jae	.Lk_advance

.Lupdate_scalar_loop:
	vmovsd	(%r10), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vmovsd	(%r9), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9)
	addq	$8, %r9
	addq	$8, %r10
	cmpq	%rcx, %r9
	jb	.Lupdate_scalar_loop

.Lk_advance:
	addq	%rsi, %r8		/* advance to B row k+1 */
	decq	%rdx
	jnz	.Lk_loop

	addq	%rsi, %r15		/* advance to C row i+1 */
	decq	%r12
	jnz	.Lrow_loop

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
