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
	sub	rsp, 32
	and	rsp, -16
	
	# [rsp+0] = alpha
	# [rsp+8] = beta
	movsd	xmm0, [rsp]
	movsd	xmm1, [rsp+8]
	
	mov	r12, rdi        # r12 = n
	mov	r13, rsi        # r13 = A
	mov	r14, rdx        # r14 = B
	mov	r15, rcx        # r15 = tmp
	mov	rbx, r8         # rbx  = x
	mov	r11, r9         # r11  = y (using r11 temporarily, but it's caller-saved... actually in SysV, r11 is not callee-saved, so I can't use it unless I save it. Let me use rbp for y.)
	
	# Actually, rbp is the frame pointer. Let me just use a stack slot or another register.
	# Let me save r9 to a stack location or use rbp carefully.
	
	# I'll store y pointer in [rsp+16]
	mov	[rsp+16], r9
	
	# Now:
	# r12 = n
	# r13 = A
	# r14 = B
	# r15 = tmp
	# rbx  = x
	# [rsp+16] = y
	# [rsp+0] = alpha
	# [rsp+8] = beta
	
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
	
	# A_row = r13 + rcx
	# B_row = r14 + rcx
	# tmp_elem = r15 + rdx
	# y_elem = [rsp+16] + rdx
	# x_base = rbx
	
	# Initialize sum_A, sum_B
	pxor	xmm0, xmm0
	pxor	xmm1, xmm1
	
	mov	r8, 0         # j = 0
	mov	rdi, r12      # rdi = n for inner loop comparison (but rdi was input... we saved n in r12)
	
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
	mov	rdi, [rsp+16]
	lea	rdi, [rdi + rdx]
	movsd	[rdi], xmm2
	
	# i++
	inc	rax
	cmp	rax, r12
	jl	.Louter
	
.Ldone:
	add	rsp, 32
	leave
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	ret

	.size	gesummv, .-gesummv
