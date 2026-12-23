	.text
	.globl	cholesky
	.type	cholesky, @function
	.align 16

cholesky:
	# System V: rdi = n, rsi = A
	# Return value in rax
	#
	# Save callee-saved registers
	push	rbp
	push	r12
	push	r13
	push	r14
	push	r15
	push	r16
	push	r8
	push	r9
	push	r10
	push	r11

	mov	r12, rdi      # n
	mov	r13, rsi      # A pointer

	# If n < 1, return 0 (though problem says n >= 1)
	cmp	r12, 1
	jl	.Ldone

	mov	r14, 0        # i (0-based outer loop counter)

.Louter_i:
	# r14 = i (0-based row index)
	# Compute base pointer for row i: A + i * n * 8
	mov	r16, r14
	imul	r16, r12     # r16 = i * n
	lea	r16, [r16*8]  # r16 = i * n * 8 (byte offset)
	lea	r16, [r13 + r16]  # r16 = &A[i][0]

	# j goes from 0 to i (inclusive)
	mov	rax, 0        # j = 0

.Linner_j:
	# rax = j (0-based)
	# Compute sum = sum_{k=0}^{j-1} A[i][k] * A[j][k]

	# Pointer to A[i][j]: r16 + j*8
	lea	r8, [r16 + rax*8]  # r8 = &A[i][j]

	# sum = 0
	pxor	xmm0, xmm0  # xmm0 = 0.0

	# If j == 0, skip inner sum loop
	test	rax, rax
	jz	.Lafter_sum

	# Inner loop: k = 0 to j-1
	mov	r10, 0       # k = 0

.Linner_k:
	# r10 = k
	# A[i][k] is at r16 + k*8
	lea	r9, [r16 + r10*8]  # r9 = &A[i][k]

	# A[j][k] is at A + j*n + k, so byte offset = (j*n + k) * 8
	# = A + (rax * r12 + r10) * 8
	mov	r11, rax
	imul	r11, r12     # r11 = j * n
	add	r11, r10      # r11 = j*n + k
	shl	r11, 3        # r11 = (j*n + k) * 8
	lea	r11, [r13 + r11]  # r11 = &A[j][k]

	# Load and multiply
	movsd	xmm1, [r9]
	movsd	xmm2, [r11]
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1

	inc	r10
	cmp	r10, rax
	jl	.Linner_k

.Lafter_sum:
	# xmm0 = sum
	# Load current A[i][j]
	movsd	xmm1, [r8]
	subsd	xmm1, xmm0   # xmm1 = A[i][j] - sum

	# Check if j == i (diagonal element)
	cmp	rax, r14
	je	.Ldiagonal

	# Off-diagonal: A[i][j] = xmm1 / A[j][j]
	# Load A[j][j]: A + j*n + j
	mov	r11, rax
	imul	r11, r12     # r11 = j*n
	add	r11, rax      # r11 = j*n + j
	shl	r11, 3        # r11 = (j*n + j) * 8
	lea	r11, [r13 + r11]
	movsd	xmm2, [r11]
	divsd	xmm1, xmm2
	movsd	[r8], xmm1

	inc	rax
	cmp	rax, r14
	jle	.Linner_j
	jmp	.Lnext_i

.Ldiagonal:
	# xmm1 = A[i][i] - sum
	# Check if xmm1 > 0 (and not NaN)
	pxor	xmm2, xmm2
	ucomisd	xmm1, xmm2
	jbe	.Lnot_pd    # if xmm1 <= 0 or NaN, not positive definite

	# A[i][i] = sqrt(xmm1)
	sqrtsd	xmm1, xmm1
	movsd	[r8], xmm1

	inc	rax
	cmp	rax, r14
	jle	.Linner_j
	jmp	.Lnext_i

.Lnot_pd:
	# Return i + 1 (1-based)
	# i = r14 (0-based), so return r14 + 1
	lea	rax, [r14 + 1]
	jmp	.Lfinish

.Lnext_i:
	inc	r14
	cmp	r14, r12
	jl	.Louter_i

.Ldone:
	xor	eax, eax

.Lfinish:
	# Restore callee-saved registers
	pop	r11
	pop	r10
	pop	r9
	pop	r8
	pop	r16
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbp
	ret

	.size	cholesky, .-cholesky

	.section	.note.GNU-stack, "", @progbits
