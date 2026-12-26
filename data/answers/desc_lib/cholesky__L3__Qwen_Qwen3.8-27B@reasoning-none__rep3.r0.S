	.text
	.globl	cholesky
	.type	cholesky, @function
	.align 16

cholesky:
	# System V: rdi = n, rsi = A
	# Return value in rax

	# We need:
	# rdi = n
	# rsi = A (pointer)
	#
	# Algorithm for Cholesky decomposition (lower triangle):
	# For i = 0 to n-1:
	#   For j = 0 to i:
	#     sum = 0
	#     For k = 0 to j-1:
	#       sum += A[i][k] * A[j][k]
	#     if j == i:
	#       val = A[i][i] - sum
	#       if val <= 0: return i+1
	#       A[i][i] = sqrt(val)
	#     else:
	#       A[i][j] = (A[i][j] - sum) / A[j][j]
	#
	# Memory layout: A is n x n row-major. A[i*n + j]
	# We only read/write the lower triangle (i >= j).
	# Elements A[i][j] for i >= j are in the lower triangle.
	# But note: when we compute A[i][j] for i >= j, we need A[i][k] and A[j][k]
	# for k < j. Since k < j <= i, both A[i][k] and A[j][k] are in the lower
	# triangle (row i, col k with i >= k; row j, col k with j >= k). Good.

	push	rbp
	mov	rbp, rsp
	# Save rsi (A pointer) and rdi (n) to callee-saved registers
	mov	r12, rdi      # n in r12
	mov	r13, rsi      # A in r13

	# Initialize loop variables
	mov	rax, 1        # i = 1 (we'll do 1-based for i, 0-based for j and k)
	
	# If n == 0, return 0 immediately. But problem says n >= 1.
	# Still, let's handle n == 0 just in case.
	cmp	r12, 1
	jl	.Ldone

.Louter_i:
	# rax = i (1-based), so row index i-1 in 0-based
	# Let's use: i0 = rax - 1
	# For j from 0 to i-1 (0-based j), compute A[i0][j]
	
	mov	r14, rax      # i (1-based)
	dec	r14           # i0 = i - 1 (0-based row index)
	
	# Pointer to A[i0][0]
	# A[i0*n + 0] = A + i0*n*8 bytes
	mov	r15, r13
	imul	r15d, r12d
	# r15 = A + i0 * n * 8
	# Actually, imul r15d, r12d computes r15d = r15d * r12d, but we want i0 * n
	# Let me redo:
	# r15 = A
	# r15 = A + (i0 * n) * 8
	mov	r15, r13
	mov	r16d, r14d    # r16 = i0
	imul	r16d, r12d   # r16 = i0 * n (could overflow for large n, but n is long... 
	# Actually n is long (64-bit). Let me use 64-bit multiply.
	# Let me restart the pointer calculation more carefully.

	# Let me restructure with clear variable usage:
	# r12 = n
	# r13 = A
	# rax = i (1-based, from 1 to n)
	# i0 = rax - 1

	# Compute base pointer for row i0: A + i0 * n * 8
	mov	r15, r13
	lea	r15, [r15 + r15*0]  # just to ensure r15 = A
	# Use 64-bit multiply:
	mov	r16, rax
	dec	r16         # r16 = i0
	imul	r16, r12    # r16 = i0 * n
	# Now r15 = A + r16 * 8
	lea	r15, [r15 + r16*8]
	# r15 now points to A[i0][0]

	# j goes from 0 to i-1 (0-based)
	mov	rcx, 0       # j = 0
	# r14 = i (1-based) = number of j iterations
	mov	r14, rax     # r14 = i (upper bound for j, exclusive in 0-based: j < i)

.Linner_j:
	# rcx = j (0-based)
	# Compute A[i0][j]
	# First compute sum = sum_{k=0}^{j-1} A[i0][k] * A[j][k]
	
	# Pointer to A[i0][j]: r15 + j*8
	lea	r8, [r15 + rcx*8]  # r8 = &A[i0][j]
	
	# sum = 0
	pxor xmm0, xmm0  # xmm0 = 0.0
	
	# If j == 0, sum remains 0, skip inner loop
	cmp	rcx, 0
	jz	.Lafter_sum

	# Inner loop: k = 0 to j-1
	mov	r11, rcx     # r11 = j (upper bound for k)
	mov	r10, 0       # r10 = k = 0

.Linner_k:
	# r10 = k
	# A[i0][k] is at r15 + k*8
	lea	r9, [r15 + r10*8]  # r9 = &A[i0][k]
	
	# A[j][k] is at A + j*n + k, times 8
	# Let me precompute pointer to row j: A + j*n*8
	# We can compute this once per j
	# Let me compute A[j*n + k]:
	# row_j_base = A + j*n*8
	# We'll compute this before the k loop.
	
	# Actually, let me restructure: compute row_j_base before the k loop.
	# But I'm already in the k loop. Let me fix this.
	
	# I'll recompute: A[j*n + k]
	# = (A + j*n) + k, all * 8
	# j = rcx, k = r10
	# A + rcx*r12 + r10, all * 8
	
	# Let me just compute the address directly:
	# addr = r13 + (rcx * r12 + r10) * 8
	# This is expensive per iteration. Better to precompute row_j_base.
	
	# I'll restructure the j loop to precompute row_j_base.
	# For now, let me just do it inline for correctness, optimize later.
	
	# Compute A[j][k]:
	# temp = rcx * r12 + r10
	# addr = r13 + temp * 8
	
	# Use mulx or imul? Let's use:
	mov	r17, rcx
	imul	r17, r12     # r17 = j * n
	add	r17, r10      # r17 = j*n + k
	lea	r17, [r13 + r17*8]  # r17 = &A[j][k]
	
	# Load A[i0][k] and A[j][k]
	movsd xmm1, [r9]
	movsd xmm2, [r17]
	mulsd xmm1, xmm2
	addsd xmm0, xmm1
	
	inc	r10
	cmp	r10, r11
	jl	.Linner_k

.Lafter_sum:
	# xmm0 = sum
	# Load current A[i0][j]
	movsd xmm1, [r8]
	subsd xmm1, xmm0   # xmm1 = A[i0][j] - sum
	
	# Check if j == i0 (diagonal)
	cmp	rcx, r14d     # r14 = i (1-based), i0 = r14-1, so j == i0 iff rcx == r14-1
	# Better: cmp rcx, r14; j == i0 means rcx == r14 - 1
	# Let me compute i0 in a register
	# i0 = rax - 1
	mov	r18d, eax
	dec	r18d           # r18 = i0
	cmp	rcx, r18
	je	.Ldiagonal
	
	# Off-diagonal: A[i0][j] = xmm1 / A[j][j]
	# Load A[j][j]
	# A[j*n + j]
	mov	r17, rcx
	imul	r17, r12     # r17 = j*n
	add	r17, rcx      # r17 = j*n + j
	lea	r17, [r13 + r17*8]
	movsd xmm2, [r17]
	divsd xmm1, xmm2
	movsd [r8], xmm1
	
	inc	rcx
	cmp	rcx, r14
	jl	.Linner_j
	
	jmp	.Lnext_i

.Ldiagonal:
	# xmm1 = A[i0][i0] - sum
	# Check if xmm1 > 0
	# ucomisd with zero
	pxor xmm2, xmm2
	ucomisd xmm1, xmm2
	jbe	.Lnot_pd    # if xmm1 <= 0 or NaN, not positive definite
	
	# A[i0][i0] = sqrt(xmm1)
	sqrtsd xmm1, xmm1
	movsd [r8], xmm1
	
	inc	rcx
	cmp	rcx, r14
	jl	.Linner_j
	
	jmp	.Lnext_i

.Lnot_pd:
	# Return i+1 = rax + 1
	mov	rax, rax
	inc	rax
	leave
	ret

.Lnext_i:
	inc	rax
	cmp	rax, r12
	jle	.Louter_i

.Ldone:
	xor	eax, eax
	leave
	ret

	.size	cholesky, .-cholesky

	.section	.note.GNU-stack, "", @progbits
