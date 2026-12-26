	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve the dimensions in callee-saved registers. */
	movq	%rdi, %r12		/* ni: rows remaining */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */

	/* Array pointers and stack-passed arguments. */
	movq	%r8, %rbx		/* current tmp row */
	movq	%r9, %rbp		/* current A row */
	movq	56(%rsp), %r8		/* B base */
	movq	64(%rsp), %r9		/* C base */
	movq	72(%rsp), %r10		/* current D row */

	/* B/tmp row stride and C/D row stride, in bytes. */
	leaq	(, %r13, 8), %rsi
	leaq	(, %r15, 8), %rdi

	/* Vector copies of alpha and beta; xmm0/xmm1 remain scalar copies. */
	vbroadcastsd	%xmm0, %ymm2
	vbroadcastsd	%xmm1, %ymm3

	testq	%r12, %r12
	jle	.Ldone

.Lrow_loop:
	/* Stage 1: tmp(i,j) = alpha * sum_k A(i,k) * B(k,j). */
	xorl	%edx, %edx		/* j = 0 */
	movq	%r13, %r11
	andq	$-4, %r11		/* largest multiple of four <= nj */

.Lstage1_vector:
	cmpq	%r11, %rdx
	jge	.Lstage1_scalar

	vxorpd	%ymm4, %ymm4, %ymm4
	xorl	%ecx, %ecx		/* k = 0 */
	leaq	(%r8, %rdx, 8), %rax	/* &B(0,j) */

.Lstage1_vector_k:
	cmpq	%r14, %rcx
	jge	.Lstage1_vector_k_done

	vbroadcastsd	(%rbp, %rcx, 8), %ymm6
	vmovupd	(%rax), %ymm5
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4

	addq	%rsi, %rax		/* next B row */
	incq	%rcx
	jmp	.Lstage1_vector_k

.Lstage1_vector_k_done:
	vmulpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%rbx, %rdx, 8)
	addq	$4, %rdx
	jmp	.Lstage1_vector

.Lstage1_scalar:
	cmpq	%r13, %rdx
	jge	.Lstage2_begin

	vxorpd	%xmm4, %xmm4, %xmm4
	xorl	%ecx, %ecx		/* k = 0 */
	leaq	(%r8, %rdx, 8), %rax	/* &B(0,j) */

.Lstage1_scalar_k:
	cmpq	%r14, %rcx
	jge	.Lstage1_scalar_k_done

	vmovsd	(%rbp, %rcx, 8), %xmm6
	vmulsd	(%rax), %xmm6, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

	addq	%rsi, %rax
	incq	%rcx
	jmp	.Lstage1_scalar_k

.Lstage1_scalar_k_done:
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rbx, %rdx, 8)
	incq	%rdx
	jmp	.Lstage1_scalar

.Lstage2_begin:
	/* Stage 2: D(i,l) = beta*D(i,l) + sum_j tmp(i,j)*C(j,l). */
	xorl	%edx, %edx		/* l = 0 */
	movq	%r15, %r11
	andq	$-4, %r11		/* largest multiple of four <= nl */

.Lstage2_vector:
	cmpq	%r11, %rdx
	jge	.Lstage2_scalar

	vmovupd	(%r10, %rdx, 8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4	/* beta * original D */
	xorl	%ecx, %ecx		/* j = 0 */
	leaq	(%r9, %rdx, 8), %rax	/* &C(0,l) */

.Lstage2_vector_j:
	cmpq	%r13, %rcx
	jge	.Lstage2_vector_j_done

	vbroadcastsd	(%rbx, %rcx, 8), %ymm6
	vmovupd	(%rax), %ymm5
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4

	addq	%rdi, %rax		/* next C row */
	incq	%rcx
	jmp	.Lstage2_vector_j

.Lstage2_vector_j_done:
	vmovupd	%ymm4, (%r10, %rdx, 8)
	addq	$4, %rdx
	jmp	.Lstage2_vector

.Lstage2_scalar:
	cmpq	%r15, %rdx
	jge	.Lrow_done

	vmovsd	(%r10, %rdx, 8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4	/* beta * original D */
	xorl	%ecx, %ecx		/* j = 0 */
	leaq	(%r9, %rdx, 8), %rax	/* &C(0,l) */

.Lstage2_scalar_j:
	cmpq	%r13, %rcx
	jge	.Lstage2_scalar_j_done

	vmovsd	(%rbx, %rcx, 8), %xmm6
	vmulsd	(%rax), %xmm6, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

	addq	%rdi, %rax
	incq	%rcx
	jmp	.Lstage2_scalar_j

.Lstage2_scalar_j_done:
	vmovsd	%xmm4, (%r10, %rdx, 8)
	incq	%rdx
	jmp	.Lstage2_scalar

.Lrow_done:
	/* Advance to the next rows of A, tmp, and D. */
	leaq	(, %r14, 8), %rax
	addq	%rax, %rbp
	addq	%rsi, %rbx
	addq	%rdi, %r10

	decq	%r12
	jnz	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
