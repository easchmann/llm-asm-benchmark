	.globl atax
	.type atax, @function

atax:
	# System V calling convention:
	#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
	# All are 64-bit (long / pointer), all caller-saved.

	# ============ First pass: tmp = A * x ============
	# tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]

	xor	r12, r12			# i = 0

.Lfp_outer:
	# r10 = &A[i][0] = A + i*n
	mov	r10, r12
	imul	r10, rsi			# r10 = i * n
	lea	r10, [rdx + r10*8]		# r10 = A + i*n*8

	mov	r11, rcx			# r11 = x (start)
	mov	r13, rsi			# r13 = n (inner loop count)
	xorpd	xmm0, xmm0		# acc = 0.0

.Lfp_inner:
	movsd	xmm1, [r10]
	mulsd	xmm1, [r11]
	addsd	xmm0, xmm1
	add	r10, 8
	add	r11, 8
	dec	r13
	jnz	.Lfp_inner

	movsd	[r9 + r12*8], xmm0	# tmp[i] = acc
	inc	r12
	cmp	r12, rdi
	jl	.Lfp_outer

	# ============ Second pass: y = A^T * tmp ============
	# y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]

	xor	r12, r12			# j = 0

.Lsp_outer:
	# r10 = &A[0][j] = A + j*8
	lea	r10, [rdx + r12*8]

	mov	r11, r9			# r11 = tmp
	mov	r13, rdi			# r13 = m (inner loop count)
	mov	r14, rsi			# r14 = n
	shl	r14, 3			# r14 = n * 8 (byte stride between rows)
	xorpd	xmm0, xmm0		# acc = 0.0

.Lsp_inner:
	movsd	xmm1, [r10]
	mulsd	xmm1, [r11]
	addsd	xmm0, xmm1
	add	r10, r14			# advance to next row, same column
	add	r11, 8			# advance to next tmp element
	dec	r13
	jnz	.Lsp_inner

	movsd	[r8 + r12*8], xmm0	# y[j] = acc
	inc	r12
	cmp	r12, rsi
	jl	.Lsp_outer

	ret
	.size atax, .-atax
