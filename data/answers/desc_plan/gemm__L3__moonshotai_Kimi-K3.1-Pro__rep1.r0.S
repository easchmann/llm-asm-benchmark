	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save arguments in their working registers. */
	movq	%rdi, %r12		/* rows remaining: ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* current C row */
	movq	%r8, %rbx		/* current A row */
	movq	%r9, %rbp		/* B base pointer */

	leaq	0(,%rsi,8), %r10	/* B/C row stride: 8*nj */
	leaq	0(,%rdx,8), %r11	/* A row stride: 8*nk */

	movq	%rsi, %r9
	andq	$-4, %r9		/* nv = nj rounded down to a multiple of 4 */

	/* Replicate alpha and beta into all four packed-double lanes. */
	vmovddup	%xmm0, %xmm8
	vinsertf128	$1, %xmm8, %ymm8, %ymm8
	vmovddup	%xmm1, %xmm9
	vinsertf128	$1, %xmm9, %ymm9, %ymm9

.Lrow_loop:
	/* Scale the current C row by beta. */
	xorl	%edx, %edx		/* j = 0 */

.Lscale_vector_loop:
	cmpq	%r9, %rdx
	jae	.Lscale_scalar_loop
	vmovupd	(%r15,%rdx,8), %ymm1
	vmulpd	%ymm9, %ymm1, %ymm1
	vmovupd	%ymm1, (%r15,%rdx,8)
	addq	$4, %rdx
	jmp	.Lscale_vector_loop

.Lscale_scalar_loop:
	cmpq	%r13, %rdx
	jae	.Lscale_done
	vmulsd	(%r15,%rdx,8), %xmm9, %xmm1
	vmovsd	%xmm1, (%r15,%rdx,8)
	incq	%rdx
	jmp	.Lscale_scalar_loop

.Lscale_done:
	/* Accumulate alpha*A[i,k]*B[k,j] in increasing k order. */
	xorl	%esi, %esi		/* k = 0 */
	movq	%rbx, %rdi		/* &A[i,0] */
	movq	%rbp, %rcx		/* &B[0,0] */

.Lk_loop:
	vbroadcastsd	(%rdi), %ymm0
	vmulpd	%ymm8, %ymm0, %ymm0	/* all lanes: t = alpha*A[i,k] */

	xorl	%edx, %edx		/* j = 0 */

.Laccum_vector_loop:
	cmpq	%r9, %rdx
	jae	.Laccum_scalar_loop
	vmovupd	(%rcx,%rdx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r15,%rdx,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%rdx,8)
	addq	$4, %rdx
	jmp	.Laccum_vector_loop

.Laccum_scalar_loop:
	cmpq	%r13, %rdx
	jae	.Laccum_done
	vmovsd	(%rcx,%rdx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r15,%rdx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r15,%rdx,8)
	incq	%rdx
	jmp	.Laccum_scalar_loop

.Laccum_done:
	addq	$8, %rdi		/* next A element */
	addq	%r10, %rcx		/* next B row */
	incq	%rsi
	cmpq	%r14, %rsi
	jb	.Lk_loop

	addq	%r10, %r15		/* next C row */
	addq	%r11, %rbx		/* next A row */
	decq	%r12
	jnz	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
