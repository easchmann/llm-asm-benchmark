	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	/* Preserve callee-saved registers. */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save arguments and derive loop invariants. */
	movq	%rdi, %r12		/* remaining rows = ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* current C row */
	movq	%r8,  %rbx		/* current A row */
	movq	%r9,  %rbp		/* invariant B base */

	leaq	0(,%r14,8), %rdi	/* A row stride: 8*nk */
	leaq	0(,%r13,8), %rsi	/* B/C row stride: 8*nj */

	movq	%r13, %r9
	andq	$-4, %r9
	shlq	$3, %r9			/* vector limit: 32*floor(nj/4) */

	movq	%r13, %rdx
	andq	$3, %rdx		/* scalar tail count: nj % 4 */

	vbroadcastsd	%xmm0, %ymm0	/* alpha in all lanes */
	vbroadcastsd	%xmm1, %ymm1	/* beta in all lanes */

.Lrow_loop:
	xorl	%r8d, %r8d		/* current column byte offset = 8*j */

.Lvector_test:
	cmpq	%r9, %r8
	jae	.Ltail_setup

	/* Accumulate C(i,j:j+4) dot products over all k. */
	vxorpd	%ymm2, %ymm2, %ymm2
	movq	%rbx, %rax		/* A(i,0) */
	leaq	(%rbp,%r8), %r11	/* B(0,j) */
	movq	%r14, %r10		/* k countdown */

.Lvector_k_loop:
	vbroadcastsd	(%rax), %ymm3
	vmovupd	(%r11), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$8, %rax
	addq	%rsi, %r11
	decq	%r10
	jnz	.Lvector_k_loop

	/* C(i,j:j+4) = alpha*acc + beta*C(i,j:j+4). */
	vmulpd	%ymm0, %ymm2, %ymm2
	leaq	(%r15,%r8), %rcx
	vmovupd	(%rcx), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx)

	addq	$32, %r8
	jmp	.Lvector_test

.Ltail_setup:
	movq	%rdx, %rcx		/* scalar elements remaining */
	testq	%rcx, %rcx
	jz	.Lrow_done

.Lscalar_loop:
	/* Accumulate one complete scalar dot product. */
	vxorpd	%xmm2, %xmm2, %xmm2
	movq	%rbx, %rax		/* A(i,0) */
	leaq	(%rbp,%r8), %r11	/* B(0,j) */
	movq	%r14, %r10		/* k countdown */

.Lscalar_k_loop:
	vmovsd	(%rax), %xmm3
	vmulsd	(%r11), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	addq	$8, %rax
	addq	%rsi, %r11
	decq	%r10
	jnz	.Lscalar_k_loop

	/* C(i,j) = alpha*acc + beta*C(i,j). */
	vmulsd	%xmm0, %xmm2, %xmm2
	leaq	(%r15,%r8), %rax
	vmovsd	(%rax), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax)

	addq	$8, %r8
	decq	%rcx
	jnz	.Lscalar_loop

.Lrow_done:
	addq	%rdi, %rbx		/* next A row */
	addq	%rsi, %r15		/* next C row */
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
