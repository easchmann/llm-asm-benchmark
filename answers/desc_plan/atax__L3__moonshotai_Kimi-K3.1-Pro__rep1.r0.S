	.text
	.globl	atax
	.type	atax, @function
atax:
	/* Preserve callee-saved registers and save the arguments. */
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbp		/* m */
	movq	%rsi, %rbx		/* n */
	movq	%rdx, %r12		/* A */
	movq	%rcx, %r13		/* x */
	movq	%r8,  %r14		/* y */
	movq	%r9,  %r15		/* tmp */

	/* Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]. */
	movq	%r12, %rax		/* current A element */
	movq	%r15, %r10		/* current tmp element */
	movq	%rbp, %r11		/* rows remaining */

.Lphase1_row:
	movq	%r13, %rcx		/* restart x at element zero */
	movq	%rbx, %rdx		/* columns remaining */
	vxorpd	%ymm0, %ymm0, %ymm0	/* four partial sums */

.Lphase1_vector:
	cmpq	$4, %rdx
	jb	.Lphase1_reduce

	vmovupd	(%rax), %ymm1
	vmovupd	(%rcx), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %rdx
	jmp	.Lphase1_vector

.Lphase1_reduce:
	/* Reduce the four vector lanes to one scalar in xmm0. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rdx, %rdx
	jz	.Lphase1_store

.Lphase1_tail:
	vmovsd	(%rax), %xmm1
	vmulsd	(%rcx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %rax
	addq	$8, %rcx
	decq	%rdx
	jnz	.Lphase1_tail

.Lphase1_store:
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	decq	%r11
	jnz	.Lphase1_row

	/* Initialize y to zero before accumulating A^T * tmp. */
	movq	%r14, %r10
	movq	%rbx, %rdx
	vxorpd	%ymm0, %ymm0, %ymm0

.Lzero_vector:
	cmpq	$4, %rdx
	jb	.Lzero_tail_test

	vmovupd	%ymm0, (%r10)
	addq	$32, %r10
	subq	$4, %rdx
	jmp	.Lzero_vector

.Lzero_tail_test:
	testq	%rdx, %rdx
	jz	.Lphase2_setup

.Lzero_tail:
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	decq	%rdx
	jnz	.Lzero_tail

.Lphase2_setup:
	/* Phase 2: y[j] += A[i*n+j] * tmp[i], for every row i. */
	movq	%r12, %rax		/* current A element */
	movq	%r15, %r10		/* current tmp element */
	movq	%rbp, %r11		/* rows remaining */

.Lphase2_row:
	vbroadcastsd	(%r10), %ymm2
	movq	%r14, %rcx		/* restart y at element zero */
	movq	%rbx, %rdx		/* columns remaining */

.Lphase2_vector:
	cmpq	$4, %rdx
	jb	.Lphase2_tail_test

	vmovupd	(%rax), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vmovupd	(%rcx), %ymm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx)

	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %rdx
	jmp	.Lphase2_vector

.Lphase2_tail_test:
	testq	%rdx, %rdx
	jz	.Lphase2_row_done

.Lphase2_tail:
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	(%rcx), %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx)

	addq	$8, %rax
	addq	$8, %rcx
	decq	%rdx
	jnz	.Lphase2_tail

.Lphase2_row_done:
	addq	$8, %r10
	decq	%r11
	jnz	.Lphase2_row

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
