	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		# n
	movq	%rsi, %r12		# x1
	movq	%rdx, %r13		# x2
	movq	%rcx, %r14		# y_1
	movq	%r8,  %r15		# y_2
	movq	%r9,  %rbp		# A

	# ---- x1 = x1 + A*y_1 ----
	xorl	%r8d, %r8d
.Lr1:
	movq	%r8, %rax
	imulq	%rbx, %rax
	leaq	(%rbp, %rax, 8), %r9
	xorpd	%xmm0, %xmm0
	xorl	%ecx, %ecx
.Lc1:
	cmpq	%rbx, %rcx
	jge	.La1
	movsd	(%r9, %rcx, 8), %xmm1
	mulsd	(%r14, %rcx, 8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Lc1
.La1:
	movsd	(%r12, %r8, 8), %xmm2
	addsd	%xmm0, %xmm2
	movsd	%xmm2, (%r12, %r8, 8)
	incq	%r8
	cmpq	%rbx, %r8
	jl	.Lr1

	# ---- x2 = x2 + A^T*y_2 ----
	xorl	%r8d, %r8d
.Lc2:
	xorpd	%xmm0, %xmm0
	xorl	%ecx, %ecx
.Lr2:
	cmpq	%rbx, %rcx
	jge	.La2
	movq	%rcx, %rax
	imulq	%rbx, %rax
	addq	%r8, %rax
	movsd	(%rbp, %rax, 8), %xmm1
	mulsd	(%r15, %rcx, 8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Lr2
.La2:
	movsd	(%r13, %r8, 8), %xmm2
	addsd	%xmm0, %xmm2
	movsd	%xmm2, (%r13, %r8, 8)
	incq	%r8
	cmpq	%rbx, %r8
	jl	.Lc2

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
