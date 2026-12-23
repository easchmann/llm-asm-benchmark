	.globl atax
	.type atax, @function

atax:
	# System V calling convention:
	#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

	# ============ First pass: tmp = A * x ============
	xorq	r12, r12			# i = 0

.Lfp_outer:
	movq	r10, r12			# r10 = i
	imulq	r10, rsi		# r10 = i * n
	leaq	r10, [rdx + r10*8]	# r10 = &A[i][0]

	movq	r11, rcx		# r11 = x
	movq	r13, rsi		# r13 = n
	xorpd	xmm0, xmm0		# acc = 0.0

.Lfp_inner:
	movsd	xmm1, [r10]
	mulsd	xmm1, [r11]
	addsd	xmm0, xmm1
	addq	r10, 8
	addq	r11, 8
	decq	r13
	jnz	.Lfp_inner

	movsd	[r9 + r12*8], xmm0	# tmp[i] = acc
	incq	r12
	cmpq	r12, rdi
	jl	.Lfp_outer

	# ============ Second pass: y = A^T * tmp ============
	xorq	r12, r12			# j = 0

.Lsp_outer:
	leaq	r10, [rdx + r12*8]	# r10 = &A[0][j]

	movq	r11, r9		# r11 = tmp
	movq	r13, rdi		# r13 = m
	movq	r14, rsi		# r14 = n
	shlq	$3, r14		# r14 = n * 8 (row stride in bytes)
	xorpd	xmm0, xmm0		# acc = 0.0

.Lsp_inner:
	movsd	xmm1, [r10]
	mulsd	xmm1, [r11]
	addsd	xmm0, xmm1
	addq	r10, r14		# next row, same column
	addq	r11, 8		# next tmp element
	decq	r13
	jnz	.Lsp_inner

	movsd	[r8 + r12*8], xmm0	# y[j] = acc
	incq	r12
	cmpq	r12, rsi
	jl	.Lsp_outer

	ret
	.size atax, .-atax
