	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save arguments in registers that remain live across both phases. */
	movq	%rdi, %r12		/* m */
	movq	%rsi, %r13		/* n */
	movq	%rdx, %r14		/* A */
	movq	%rcx, %r15		/* x */
	movq	%r8,  %rbx		/* y */
					/* r9 = tmp */

	movq	%r13, %r10
	andq	$-4, %r10		/* largest multiple of 4 <= n */

	/*
	 * Phase 1: tmp[i] = dot(A[i, :], x).
	 * Four dot products are accumulated in separate vector lanes.
	 */
	movq	%r14, %rdx		/* current matrix row */
	movq	%r9, %r11		/* current tmp element */
	movq	%r12, %rcx		/* row countdown */

.Ldot_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		/* j */

.Ldot_vector:
	cmpq	%r10, %rax
	jae	.Ldot_reduce
	vmovupd	(%rdx,%rax,8), %ymm1
	vmulpd	(%r15,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Ldot_vector

.Ldot_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ldot_tail:
	cmpq	%r13, %rax
	jae	.Ldot_store
	vmovsd	(%rdx,%rax,8), %xmm1
	vmulsd	(%r15,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ldot_tail

.Ldot_store:
	vmovsd	%xmm0, (%r11)
	addq	$8, %r11
	leaq	(%rdx,%r13,8), %rdx
	decq	%rcx
	jnz	.Ldot_row

	/* y has no defined input value, so initialize every element to zero. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Lzero_vector:
	cmpq	%r10, %rax
	jae	.Lzero_tail
	vmovupd	%ymm0, (%rbx,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vector

.Lzero_tail:
	cmpq	%r13, %rax
	jae	.Laccumulate_setup
	vmovsd	%xmm0, (%rbx,%rax,8)
	incq	%rax
	jmp	.Lzero_tail

	/*
	 * Phase 2: for each row i, add tmp[i] * A[i, :] to y.
	 * This computes y = A^T * tmp.
	 */
.Laccumulate_setup:
	movq	%r14, %rdx		/* current matrix row */
	movq	%r9, %r11		/* current tmp element */
	movq	%r12, %rcx		/* row countdown */

.Laccumulate_row:
	vbroadcastsd	(%r11), %ymm0
	xorl	%eax, %eax		/* j */

.Laccumulate_vector:
	cmpq	%r10, %rax
	jae	.Laccumulate_tail
	vmovupd	(%rbx,%rax,8), %ymm1
	vmulpd	(%rdx,%rax,8), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rax,8)
	addq	$4, %rax
	jmp	.Laccumulate_vector

.Laccumulate_tail:
	cmpq	%r13, %rax
	jae	.Laccumulate_next
	vmovsd	(%rdx,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rbx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax,8)
	incq	%rax
	jmp	.Laccumulate_tail

.Laccumulate_next:
	addq	$8, %r11
	leaq	(%rdx,%r13,8), %rdx
	decq	%rcx
	jnz	.Laccumulate_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
