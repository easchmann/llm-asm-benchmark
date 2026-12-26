	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* The fifth push moved the stack argument r from 8 to 48(%rsp). */
	movq	48(%rsp), %r14		/* r */

	movq	%rdi, %r12
	andq	$-4, %r12		/* m_vec = m rounded down to a multiple of 4 */

	movq	%rdi, %r15
	shlq	$3, %r15		/* row_bytes = 8*m */
	movq	%rdx, %r13		/* current A row */

	/* Initialize every element of s to zero. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		/* j = 0 */

.Linit_vector_test:
	cmpq	%r12, %rax
	jge	.Linit_scalar_test
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Linit_vector_test

.Linit_scalar_test:
	cmpq	%rdi, %rax
	jge	.Linit_done
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Linit_scalar_test

.Linit_done:
	xorl	%ebx, %ebx		/* i = 0 */

.Lrow_test:
	cmpq	%rsi, %rbx
	jge	.Ldone

	vbroadcastsd	(%r14,%rbx,8), %ymm1	/* r[i] in every lane */
	vxorpd	%ymm0, %ymm0, %ymm0		/* vector q accumulator */
	xorl	%eax, %eax			/* j = 0 */

.Lrow_vector_test:
	cmpq	%r12, %rax
	jge	.Lrow_vector_done

	/* Load A once and use it for both updates. */
	vmovupd	(%r13,%rax,8), %ymm2

	vmovupd	(%rcx,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)

	vmovupd	(%r9,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	$4, %rax
	jmp	.Lrow_vector_test

.Lrow_vector_done:
	/* Reduce the four q lanes to a scalar in the low lane of xmm0. */
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	movq	%r12, %rax		/* j = m_vec */

.Lrow_scalar_test:
	cmpq	%rdi, %rax
	jge	.Lstore_q

	vmovsd	(%r13,%rax,8), %xmm2	/* A[i,j] */

	/* s[j] += r[i] * A[i,j] */
	vmulsd	%xmm2, %xmm1, %xmm3
	vaddsd	(%rcx,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)

	/* q[i] += A[i,j] * p[j] */
	vmulsd	(%r9,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	incq	%rax
	jmp	.Lrow_scalar_test

.Lstore_q:
	vmovsd	%xmm0, (%r8,%rbx,8)
	addq	%r15, %r13		/* advance to the next A row */
	incq	%rbx
	jmp	.Lrow_test

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
