	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	/* System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack: r (8(%rsp)) */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	subq	$8, %rsp		/* align stack and room for locals */

	/* Save pointers */
	movq	%rdx, %rbx		/* A */
	movq	%rcx, %r12		/* s */
	movq	%r8,  %r13		/* q */
	movq	%r9,  %r14		/* p */
	movq	8+48(%rsp), %r15	/* r */

	/* m in %rbp, n in %rsi */
	movq	%rdi, %rbp
	movq	%rsi, %rsi		/* n already in %rsi, but keep */

	/* Compute s = A^T * r */
	/* s[i] = sum_{j=0}^{n-1} A[j*m + i] * r[j] */
	xorq	%rdi, %rdi		/* i = 0 */
.Ls_loop:
	cmpq	%rbp, %rdi
	jge	.Ls_done

	xorpd	%xmm0, %xmm0		/* accumulator = 0 */
	xorq	%rax, %rax		/* j = 0 */
	movq	%rdi, %rdx		/* column index i */
.Ls_inner:
	cmpq	%rsi, %rax
	jge	.Ls_inner_done

	/* index = j*m + i */
	imulq	%rbp, %rax, %rcx
	addq	%rdx, %rcx
	leaq	(%rbx,%rcx,8), %rcx
	movsd	(%rcx), %xmm1
	mulsd	(%r15,%rax,8), %xmm1
	addsd	%xmm1, %xmm0

	incq	%rax
	jmp	.Ls_inner
.Ls_inner_done:
	movsd	%xmm0, (%r12,%rdi,8)
	incq	%rdi
	jmp	.Ls_loop
.Ls_done:

	/* Compute q = A * p */
	/* q[j] = sum_{i=0}^{m-1} A[j*m + i] * p[i] */
	xorq	%rdi, %rdi		/* j = 0 */
.Lq_loop:
	cmpq	%rsi, %rdi
	jge	.Lq_done

	xorpd	%xmm0, %xmm0
	xorq	%rax, %rax		/* i = 0 */
	movq	%rdi, %rdx		/* j */
.Lq_inner:
	cmpq	%rbp, %rax
	jge	.Lq_inner_done

	/* index = j*m + i */
	imulq	%rbp, %rdx, %rcx
	addq	%rax, %rcx
	leaq	(%rbx,%rcx,8), %rcx
	movsd	(%rcx), %xmm1
	mulsd	(%r14,%rax,8), %xmm1
	addsd	%xmm1, %xmm0

	incq	%rax
	jmp	.Lq_inner
.Lq_inner_done:
	movsd	%xmm0, (%r13,%rdi,8)
	incq	%rdi
	jmp	.Lq_loop
.Lq_done:

	addq	$8, %rsp
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
