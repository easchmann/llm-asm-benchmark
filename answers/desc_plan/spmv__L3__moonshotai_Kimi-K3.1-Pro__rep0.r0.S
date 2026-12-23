	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	/* Load the stack argument before adjusting the stack pointer. */
	movq	8(%rsp), %r10

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %rbx		/* current rowptr pointer */
	movq	%rcx, %rbp		/* col base */
	movq	%r8, %r12		/* val base */
	movq	%r9, %r13		/* x base */
	movq	%r10, %r14		/* current y pointer */
	movq	%rdi, %r15		/* rows remaining */

.Lrow:
	movq	(%rbx), %rax		/* start = rowptr[i] */
	movq	8(%rbx), %r10		/* end = rowptr[i+1] */
	movq	%r10, %rsi
	subq	%rax, %rsi		/* nonzeros remaining in this row */

	leaq	(%rbp,%rax,8), %rcx	/* current col pointer */
	leaq	(%r12,%rax,8), %rdx	/* current val pointer */

	vxorpd	%ymm0, %ymm0, %ymm0	/* four-lane accumulator */

.Lvector_test:
	cmpq	$4, %rsi
	jb	.Lreduce

	vmovdqu	(%rcx), %ymm2		/* four 64-bit column indices */

	/* Gather clears its mask, so recreate the all-ones mask each time. */
	vpcmpeqd	%ymm4, %ymm4, %ymm4
	vgatherqpd	(%r13,%ymm2,8), %ymm4, %ymm1

	vmovupd	(%rdx), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	addq	$32, %rcx
	addq	$32, %rdx
	subq	$4, %rsi
	jmp	.Lvector_test

.Lreduce:
	/* Sum the four accumulator lanes into the low double of XMM0. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rsi, %rsi
	jz	.Lstore

.Ltail:
	movq	(%rcx), %rdi
	vmovsd	(%rdx), %xmm3
	vmulsd	(%r13,%rdi,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	addq	$8, %rcx
	addq	$8, %rdx
	decq	%rsi
	jne	.Ltail

.Lstore:
	vmovsd	%xmm0, (%r14)
	addq	$8, %rbx
	addq	$8, %r14
	decq	%r15
	jne	.Lrow

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
