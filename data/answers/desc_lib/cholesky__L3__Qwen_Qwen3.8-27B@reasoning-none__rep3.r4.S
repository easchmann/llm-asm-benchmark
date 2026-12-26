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
	mov	rax, r14
	imul	rax, r12     # rax = i * n
	lea	r8, [r13 + rax*8]  # r8 = &A[i][0]

	# j goes from 0 to i (inclusive)
	mov	rax, 0        # j = 0

.Linner_j:
	# rax = j (0-based)
	# Compute sum = sum_{k=0}^{j-1} A[i][k] * A[j][k]

	# Pointer to A[i][j]: r8 + j*8
	mov	r9, r8
	mov	rax, rax      # preserve j
	# We need a temp for j; use r10 for j value
	mov	r10, rax      # r10 = j

	# r9 = &A[i][j]
	shl	rax, 3
	lea	r9, [r8 + rax]  # r9 = &A[i][j]

	# sum = 0
	pxor	xmm0, xmm0  # xmm0 = 0.0

	# If j == 0, skip inner sum loop
	test	r10, r10
	jz	.Lafter_sum

	# Inner loop: k = 0 to j-1
	mov	r11, 0       # k = 0

.Linner_k:
	# r11 = k
	# A[i][k] is at r8 + k*8
	mov	rax, r11
	shl	rax, 3
	lea	rax, [r8 + rax]  # rax = &A[i][k]

	# A[j][k] is at A + j*n + k, so byte offset = (j*n + k) * 8
	# = A + (r10 * r12 + r11) * 8
	mov	rcx, r10
	imul	rcx, r12     # rcx = j * n
	add	rcx, r11      # rcx = j*n + k
	shl	rcx, 3        # rcx = (j*n + k) * 8
	lea	rcx, [r13 + rcx]  # rcx = &A[j][k]

	# Load and multiply
	movsd	xmm1, [rax]
	movsd	xmm2, [rcx]
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1

	inc	r11
	cmp	r11, r10
	jl	.Linner_k

.Lafter_sum:
	# xmm0 = sum
	# Load current A[i][j] from r9
	movsd	xmm1, [r9]
	subsd	xmm1, xmm0   # xmm1 = A[i][j] - sum

	# Check if j == i (diagonal element)
	cmp	r10, r14
	je	.Ldiagonal

	# Off-diagonal: A[i][j] = xmm1 / A[j][j]
	# Load A[j][j]: A + j*n + j
	mov	rcx, r10
	imul	rcx, r12     # rcx = j*n
	add	rcx, r10      # rcx = j*n + j
	shl	rcx, 3        # rcx = (j*n + j) * 8
	lea	rcx, [r13 + rcx]
	movsd	xmm2, [rcx]
	divsd	xmm1, xmm2
	movsd	[r9], xmm1

	mov	rax, r10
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
	movsd	[r9], xmm1

	mov	rax, r10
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
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbp
	ret

	.size	cholesky, .-cholesky

	.section	.note.GNU-stack, "", @progbits
