	.globl atax
	.type atax, @function

atax:
	# System V calling convention:
	#   %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp

	# ============ First pass: tmp = A * x ============
	xorq	%r12, %r12			# i = 0

.Lfp_outer:
	movq	%r12, %r10			# r10 = i
	imulq	%rsi, %r10			# r10 = i * n
	leaq	(%rdx, %r10, 8), %r10		# r10 = &A[i][0]

	movq	%rcx, %r11			# r11 = x
	movq	%rsi, %r13			# r13 = n
	xorpd	%xmm0, %xmm0		# acc = 0.0

.Lfp_inner:
	movsd	(%r10), %xmm1
	mulsd	(%r11), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %r10
	addq	$8, %r11
	decq	%r13
	jnz	.Lfp_inner

	movsd	%xmm0, (%r9, %r12, 8)		# tmp[i] = acc
	incq	%r12
	cmpq	%rdi, %r12
	jl	.Lfp_outer

	# ============ Second pass: y = A^T * tmp ============
	xorq	%r12, %r12			# j = 0

.Lsp_outer:
	leaq	(%rdx, %r12, 8), %r10		# r10 = &A[0][j]

	movq	%r9, %r11			# r11 = tmp
	movq	%rdi, %r13			# r13 = m
	movq	%rsi, %r14			# r14 = n
	shlq	$3, %r14			# r14 = n * 8 (row stride in bytes)
	xorpd	%xmm0, %xmm0		# acc = 0.0

.Lsp_inner:
	movsd	(%r10), %xmm1
	mulsd	(%r11), %xmm1
	addsd	%xmm1, %xmm0
	addq	%r14, %r10			# next row, same column
	addq	$8, %r11			# next tmp element
	decq	%r13
	jnz	.Lsp_inner

	movsd	%xmm0, (%r8, %r12, 8)		# y[j] = acc
	incq	%r12
	cmpq	%rsi, %r12
	jl	.Lsp_outer

	ret
	.size atax, .-atax
