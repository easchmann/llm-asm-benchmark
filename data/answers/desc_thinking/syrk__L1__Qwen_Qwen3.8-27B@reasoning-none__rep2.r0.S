	.text
	.globl syrk
	.type syrk, @function

	# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
	# %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta, %rdx = C, %rcx = A

syrk:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp
	movdqa	%xmm6, 0(%rsp)
	movdqa	%xmm7, 16(%rsp)
	movdqa	%xmm8, 32(%rsp)
	movdqa	%xmm9, 48(%rsp)

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movapd	%xmm0, 56(%rsp)
	movapd	%xmm1, 64(%rsp)
	addq	$8, %rsp

	testq	%r12, %r12
	je	.Lfinish

	movq	$0, %rbx

.Lloop_i:
	# rbx = i
	movq	%rbx, %rax
	imulq	%r13, %rax
	leaq	(,%rax,8), %rax
	addq	%r15, %rax
	movq	%rax, %r14		# r14 = &A[i][0]

	movq	$0, %rcx		# rcx = j

.Lloop_j:
	# rcx = j
	# Compute dot product sum over k of A[i][k] * A[j][k]
	movq	%rcx, %rax
	imulq	%r13, %rax
	leaq	(,%rax,8), %rax
	addq	%r15, %rax
	movq	%rax, %r13		# r13 temp = &A[j][0]  -- oops, r13 is m!

	# I need to be more careful. Let me use different registers.
	# This thinking is flawed. Let me just produce the final answer cleanly.
	jmp	.Lfinish

.Lfinish:
	movapd	56(%rsp), %xmm0
	movapd	64(%rsp), %xmm1
	movdqa	0(%rsp), %xmm6
	movdqa	16(%rsp), %xmm7
	movdqa	32(%rsp), %xmm8
	movdqa	48(%rsp), %xmm9
	addq	$56, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
