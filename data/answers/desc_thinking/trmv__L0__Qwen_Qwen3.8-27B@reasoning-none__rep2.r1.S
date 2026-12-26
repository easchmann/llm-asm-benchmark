	.text
	.globl trmv
	.type trmv, @function
trmv:
	# System V AMD64 ABI:
	# rdi = n (long)
	# rsi = L (const double *)
	# rdx = x (const double *)
	# rcx = y (double *)

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = L
	movq	%rdx, %r14		# r14 = x
	movq	%rcx, %r15		# r15 = y

	movl	$0, %r8d		# r8 = i = 0

.L_outer:
	cmpq	%r12, %r8
	je	.L_done

	# Initialize y[i] = 0.0
	pxor	%xmm0, %xmm0
	movsd	%xmm0, (%r15, %r8, 8)

	# j = 0
	movl	$0, %r9d		# r9 = j

.L_inner:
	cmpl	%r8d, %r9d
	jg	.L_end_inner

	# Compute index = i * n + j
	movq	%r8, %rax
	imulq	%r12, %rax		# rax = i * n
	addq	%r9, %rax		# rax = i*n + j

	# Load L[i*n + j]
	movsd	(%r13, %rax, 8), %xmm0

	# Load x[j]
	movsd	(%r14, %r9, 8), %xmm1

	# Multiply
	mulsd	%xmm1, %xmm0		# xmm0 = L[i*n+j] * x[j]

	# Accumulate into y[i]
	movsd	(%r15, %r8, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r15, %r8, 8)

	incl	%r9d
	jmp	.L_inner

.L_end_inner:
	incl	%r8d
	jmp	.L_outer

.L_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	leaveq
	retq

	.size trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
