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
	push	r10
	push	r11
	sub	rsp, 32
	and	rsp, $-16

	# System V AMD64 ABI argument mapping:
	# Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9, r10, r11
	# Float args:           xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
	#
	# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
	#
	# n     -> rdi (integer, 1st)
	# alpha -> xmm0 (float, 1st)
	# beta  -> xmm1 (float, 2nd)
	# A     -> rsi (integer, 2nd)
	# B     -> rdx (integer, 3rd)
	# tmp   -> rcx (integer, 4th)
	# x     -> r8  (integer, 5th)
	# y     -> r9  (integer, 6th)

	mov	r12, rdi        # r12 = n
	mov	r13, rsi        # r13 = A
	mov	r14, rdx        # r14 = B
	mov	r15, rcx        # r15 = tmp
	mov	rbx, r8         # rbx = x
	mov	[rsp+24], r9    # save y pointer
	movsd	[rsp+0], xmm0       # save alpha
	movsd	[rsp+8], xmm1     # save beta

	test	r12, r12
	jle	.Ldone

	mov	rax, 0        # i = 0

.Louter:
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
	lea	r11, [rbx + r10]
	movsd	xmm2, [r11]

	# Load A[i][j]
	lea	r11, [r13 + rcx + r10]
	movsd	xmm3, [r11]

	# sum_A += A[i][j] * x[j]
	mulsd	xmm3, xmm2
	addsd	xmm0, xmm3

	# Load B[i][j]
	lea	r11, [r14 + rcx + r10]
	movsd	xmm3, [r11]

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
	lea	r11, [r15 + rdx]
	movsd	[r11], xmm0

	# Load alpha, beta
	movsd	xmm2, [rsp+0]       # alpha
	movsd	xmm3, [rsp+8]     # beta

	# y[i] = alpha * sum_A + beta * sum_B
	mulsd	xmm2, xmm0        # alpha * sum_A
	mulsd	xmm3, xmm1        # beta * sum_B
	addsd	xmm2, xmm3        # alpha*sum_A + beta*sum_B

	# Store to y[i]
	mov	r11, [rsp+24]
	lea	r11, [r11 + rdx]
	movsd	[r11], xmm2

	# i++
	inc	rax
	cmp	rax, r12
	jl	.Louter

.Ldone:
	add	rsp, 32
	pop	r11
	pop	r10
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size	gesummv, .-gesummv
