	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	sub	rsp, 48
	and	rsp, -16
	
	# Save alpha and beta to stack
	# rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = B, r9 = tmp, r10 = x, r11 = y
	# Wait, System V ABI for x86-64 Linux:
	# rdi = n
	# rsi = alpha
	# rdx = beta
	# rcx = A
	# r8 = B
	# r9 = tmp
	# r10 = x
	# r11 = y
	
	# Let me re-verify the calling convention:
	# The function signature is:
	# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
	# 
	# In System V AMD64 ABI:
	# - First integer/pointer argument: rdi
	# - First double argument: xmm0
	# - Second double argument: xmm1
	# - Third integer/pointer argument: rdx
	# - Fourth integer/pointer argument: rcx
	# - Fifth integer/pointer argument: r8
	# - Sixth integer/pointer argument: r9
	# - Seventh integer/pointer argument: r10
	# - Eighth integer/pointer argument: r11
	#
	# But wait, the arguments are:
	# n (long) -> integer -> rdi
	# alpha (double) -> double -> xmm0
	# beta (double) -> double -> xmm1
	# A (pointer) -> rdx
	# B (pointer) -> rcx
	# tmp (pointer) -> r8
	# x (pointer) -> r9
	# y (pointer) -> r10
	#
	# Actually, I need to be more careful. The ABI passes integer and pointer arguments in the general-purpose registers in order, and floating-point arguments in XMM registers in order. So:
	# 
	# Argument order: n, alpha, beta, A, B, tmp, x, y
	# 
	# - n: integer -> rdi
	# - alpha: double -> xmm0
	# - beta: double -> xmm1
	# - A: pointer -> rsi (next integer register after rdi)
	# - B: pointer -> rdx
	# - tmp: pointer -> rcx
	# - x: pointer -> r8
	# - y: pointer -> r9
	#
	# Wait, I was wrong. Let me look at this again.
	#
	# The order of integer/pointer registers is: rdi, rsi, rdx, rcx, r8, r9, r10, r11
	# The order of XMM registers for floating point is: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
	#
	# So:
	# - n (integer) -> rdi
	# - alpha (double) -> xmm0
	# - beta (double) -> xmm1
	# - A (pointer) -> rsi
	# - B (pointer) -> rdx
	# - tmp (pointer) -> rcx
	# - x (pointer) -> r8
	# - y (pointer) -> r9
	
	mov	r12, rdi        # r12 = n
	mov	r13, rsi        # r13 = A
	mov	r14, rdx        # r14 = B
	mov	r15, rcx        # r15 = tmp
	mov	rbx, r8         # rbx = x
	mov	[rsp+40], r9    # save y pointer
	movsd	[rsp], xmm0       # alpha
	movsd	[rsp+8], xmm1     # beta
	
	test	r12, r12
	jle	.Ldone
	
	mov	rax, 0        # i = 0
	
.Louter:
	# Compute offsets
	# row_offset = i * n * 8
	# elem_offset = i * 8
	
	mov	rcx, rax
	imul	rcx, r12
	shl	rcx, 3        # rcx = i * n * 8 (byte offset for row)
	
	mov	rdx, rax
	shl	rdx, 3        # rdx = i * 8 (byte offset for element in tmp/y)
	
	# Initialize sum_A, sum_B
	pxor	xmm0, xmm0
	pxor	xmm1, xmm1
	
	mov	r8, 0         # j = 0
	
.Linner:
	# x_j = rbx + j*8
	# a_ij = (r13 + rcx) + j*8
	# b_ij = (r14 + rcx) + j*8
	
	# Compute j*8
	mov	r10, r8
	shl	r10, 3
	
	# Load x[j]
	lea	rdi, [rbx + r10]
	movsd	xmm2, [rdi]
	
	# Load A[i][j]
	lea	rdi, [r13 + rcx + r10]
	movsd	xmm3, [rdi]
	
	# sum_A += A[i][j] * x[j]
	mulsd	xmm3, xmm2
	addsd	xmm0, xmm3
	
	# Load B[i][j]
	lea	rdi, [r14 + rcx + r10]
	movsd	xmm3, [rdi]
	
	# sum_B += B[i][j] * x[j]
	mulsd	xmm3, xmm2
	addsd	xmm1, xmm3
	
	# j++
	inc	r8
	cmp	r8, r12
	jl	.Linner
	
	# Now compute:
	# tmp[i] = sum_A
	# y[i] = alpha * sum_A + beta * sum_B
	
	# Store sum_A to tmp[i]
	lea	rdi, [r15 + rdx]
	movsd	[rdi], xmm0
	
	# Load alpha, beta
	movsd	xmm2, [rsp]       # alpha
	movsd	xmm3, [rsp+8]     # beta
	
	# y[i] = alpha * sum_A + beta * sum_B
	# = xmm2 * xmm0 + xmm3 * xmm1
	
	mulsd	xmm2, xmm0        # alpha * sum_A
	mulsd	xmm3, xmm1        # beta * sum_B
	addsd	xmm2, xmm3        # alpha*sum_A + beta*sum_B
	
	# Store to y[i]
	mov	rdi, [rsp+40]
	lea	rdi, [rdi + rdx]
	movsd	[rdi], xmm2
	
	# i++
	inc	rax
	cmp	rax, r12
	jl	.Louter
	
.Ldone:
	add	rsp, 48
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

	.size	gesummv, .-gesummv
