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

	/* Stable arguments and row pointers. */
	movq	%rdi, %r12		/* rows remaining: ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* current C row */
	movq	%r8,  %rbx		/* current A row */
	movq	%r9,  %rbp		/* original B base */

	movq	%rsi, %rax
	shlq	$3, %rax		/* byte stride of B and C rows */

	vbroadcastsd	%xmm0, %ymm14	/* alpha in every lane */
	vbroadcastsd	%xmm1, %ymm13	/* beta in every lane */

.Lrow_loop:
	/* Scale the current C row by beta. */
	movq	%r15, %rdi
	movq	%r13, %rsi

.Lscale_vector:
	cmpq	$4, %rsi
	jb	.Lscale_scalar
	vmovupd	(%rdi), %ymm0
	vmulpd	%ymm13, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rsi
	jmp	.Lscale_vector

.Lscale_scalar:
	testq	%rsi, %rsi
	jz	.Lscale_done
	vmovsd	(%rdi), %xmm0
	vmulsd	%xmm13, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rsi
	jnz	.Lscale_scalar

.Lscale_done:
	/* Traverse k in order for this row. */
	movq	%rbx, %rdx		/* &A[i,0] */
	movq	%rbp, %rcx		/* &B[0,0] */
	movq	%r14, %r8		/* k iterations remaining */

.Lk_loop:
	/* s = alpha * A[i,k], without FMA. */
	vmovsd	(%rdx), %xmm12
	vmulsd	%xmm14, %xmm12, %xmm12
	vbroadcastsd	%xmm12, %ymm11

	movq	%r15, %r9		/* current C element */
	movq	%rcx, %r10		/* current B element */
	movq	%r13, %r11		/* columns remaining */

.Lupdate_vector:
	cmpq	$4, %r11
	jb	.Lupdate_scalar
	vmovupd	(%r10), %ymm0		/* four B elements */
	vmovupd	(%r9), %ymm1		/* four C elements */
	vmulpd	%ymm11, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r9)
	addq	$32, %r9
	addq	$32, %r10
	subq	$4, %r11
	jmp	.Lupdate_vector

.Lupdate_scalar:
	testq	%r11, %r11
	jz	.Lupdate_done
	vmovsd	(%r10), %xmm0
	vmulsd	%xmm12, %xmm0, %xmm0
	vmovsd	(%r9), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r9)
	addq	$8, %r9
	addq	$8, %r10
	decq	%r11
	jnz	.Lupdate_scalar

.Lupdate_done:
	addq	$8, %rdx		/* next A[i,k] */
	addq	%rax, %rcx		/* next B row */
	decq	%r8
	jnz	.Lk_loop

	/* RDX now points just past the completed A row. */
	movq	%rdx, %rbx
	addq	%rax, %r15		/* next C row */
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
