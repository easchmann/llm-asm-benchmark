	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	/* Fetch the stack-passed r argument before changing rsp. */
	movq	8(%rsp), %r11

	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* m */
	movq	%rsi, %r13		/* rows remaining: n */
	movq	%rdx, %r14		/* current A row */
	movq	%rcx, %r15		/* s */
	movq	%r9, %rbx		/* p */
	movq	%r11, %rbp		/* current r element */
					/* r8 remains current q element */

	movq	%rdi, %r10
	andq	$-4, %r10		/* m rounded down to a multiple of 4 */

	/* Initialize every element of s to zero. */
	xorl	%eax, %eax
	vxorpd	%ymm0, %ymm0, %ymm0

.Linit_s_vector:
	cmpq	%r10, %rax
	jge	.Linit_s_scalar
	vmovupd	%ymm0, (%r15,%rax,8)
	addq	$4, %rax
	jmp	.Linit_s_vector

.Linit_s_scalar:
	cmpq	%r12, %rax
	jge	.Lrow_loop
	vmovsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	jmp	.Linit_s_scalar

.Lrow_loop:
	vbroadcastsd	(%rbp), %ymm3	/* r[i] in every lane */
	vxorpd	%ymm0, %ymm0, %ymm0	/* q[i] accumulator */
	xorl	%eax, %eax		/* j = 0 */

.Lrow_vector:
	cmpq	%r10, %rax
	jge	.Lreduce_q

	vmovupd	(%r14,%rax,8), %ymm1	/* four A elements */
	vmovupd	(%rbx,%rax,8), %ymm2	/* four p elements */
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmulpd	%ymm3, %ymm1, %ymm2	/* r[i] * A elements */
	vmovupd	(%r15,%rax,8), %ymm4
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%r15,%rax,8)

	addq	$4, %rax
	jmp	.Lrow_vector

.Lreduce_q:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lrow_scalar:
	cmpq	%r12, %rax
	jge	.Lstore_q

	vmovsd	(%r14,%rax,8), %xmm1
	vmovsd	(%rbx,%rax,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	vmulsd	%xmm3, %xmm1, %xmm1
	vmovsd	(%r15,%rax,8), %xmm4
	vaddsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r15,%rax,8)

	incq	%rax
	jmp	.Lrow_scalar

.Lstore_q:
	vmovsd	%xmm0, (%r8)

	leaq	(%r14,%r12,8), %r14	/* advance A by one complete row */
	addq	$8, %rbp
	addq	$8, %r8
	decq	%r13
	jne	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
