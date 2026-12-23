	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	/* Load the stack argument before changing the stack pointer. */
	movq	8(%rsp), %r10		/* r10 = current r pointer */

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		/* rbx = m */
	movq	%rsi, %rbp		/* rbp = rows remaining */
	movq	%rdx, %r12		/* r12 = current A row */
	movq	%rcx, %r13		/* r13 = s base */
	movq	%r8, %r14		/* r14 = current q pointer */
	movq	%r9, %r15		/* r15 = p base */
	leaq	0(,%rdi,8), %r11	/* r11 = A row stride in bytes */

	movq	%rbx, %rcx
	andq	$-4, %rcx		/* rcx = m rounded down to a multiple of 4 */

	/* Initialize every element of s to zero. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Linit_vector:
	cmpq	%rcx, %rax
	jae	.Linit_scalar
	vmovupd	%ymm0, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Linit_vector

.Linit_scalar:
	cmpq	%rbx, %rax
	jae	.Lrow_loop
	vmovsd	%xmm0, (%r13,%rax,8)
	incq	%rax
	jmp	.Linit_scalar

.Lrow_loop:
	/* ymm4 contains r[i] in every lane; xmm4 contains it in lane 0. */
	vbroadcastsd	(%r10), %ymm4
	vxorpd	%ymm0, %ymm0, %ymm0	/* four-lane q accumulator */
	xorl	%eax, %eax		/* j = 0 */

.Lrow_vector:
	cmpq	%rcx, %rax
	jae	.Lreduce_q

	/* Load A once and use it for both q[i] and the s updates. */
	vmovupd	(%r12,%rax,8), %ymm1
	vmovupd	(%r15,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	(%r13,%rax,8), %ymm3
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%r13,%rax,8)

	addq	$4, %rax
	jmp	.Lrow_vector

.Lreduce_q:
	/* Reduce the four q partial sums to the low scalar lane of xmm0. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lrow_scalar:
	cmpq	%rbx, %rax
	jae	.Lstore_q

	vmovsd	(%r12,%rax,8), %xmm1
	vmulsd	(%r15,%rax,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%r13,%rax,8)

	incq	%rax
	jmp	.Lrow_scalar

.Lstore_q:
	vmovsd	%xmm0, (%r14)

	addq	%r11, %r12		/* advance to the next A row */
	addq	$8, %r14
	addq	$8, %r10
	decq	%rbp
	jne	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
