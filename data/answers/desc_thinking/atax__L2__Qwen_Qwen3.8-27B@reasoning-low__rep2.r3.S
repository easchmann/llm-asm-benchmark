	.globl atax
	.type atax, @function

atax:
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# System V calling convention:
	#   %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp

	# ============ First pass: tmp = A * x ============
	xorq	%r12, %r12

.Lfp_outer:
	movq	%r12, %r10
	imulq	%rsi, %r10
	leaq	(%rdx, %r10, 8), %r10

	movq	%rcx, %r11
	movq	%rsi, %r13
	xorpd	%xmm0, %xmm0

.Lfp_inner:
	movsd	(%r10), %xmm1
	mulsd	(%r11), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %r10
	addq	$8, %r11
	decq	%r13
	jnz	.Lfp_inner

	movsd	%xmm0, (%r9, %r12, 8)
	incq	%r12
	cmpq	%rdi, %r12
	jl	.Lfp_outer

	# ============ Second pass: y = A^T * tmp ============
	xorq	%r12, %r12

.Lsp_outer:
	leaq	(%rdx, %r12, 8), %r10

	movq	%r9, %r11
	movq	%rdi, %r13
	movq	%rsi, %r14
	shlq	$3, %r14
	xorpd	%xmm0, %xmm0

.Lsp_inner:
	movsd	(%r10), %xmm1
	mulsd	(%r11), %xmm1
	addsd	%xmm1, %xmm0
	addq	%r14, %r10
	addq	$8, %r11
	decq	%r13
	jnz	.Lsp_inner

	movsd	%xmm0, (%r8, %r12, 8)
	incq	%r12
	cmpq	%rsi, %r12
	jl	.Lsp_outer

	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size atax, .-atax
