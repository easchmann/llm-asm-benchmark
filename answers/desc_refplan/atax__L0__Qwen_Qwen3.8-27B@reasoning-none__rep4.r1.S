	.text
	.globl atax
	.type atax, @function

atax:
	# Arguments (System V):
	#   rdi = m
	#   rsi = n
	#   rdx = A
	#   rcx = x
	#   r8  = y
	#   r9  = tmp

	# We'll use:
	#   rdi = m (outer loop counter, remaining rows)
	#   rsi = n
	#   rdx = A row pointer (advances by 8*n per row)
	#   rcx = x pointer
	#   r8  = y pointer
	#   r9  = tmp pointer (advances by 8 per row)
	#   r10 = j (column index)
	#   r11 = n & ~3 (end of vector part)
	#   r12 = 8*n (row stride in bytes) -- we need this, so use r12 (callee-saved)
	#   r13 = scratch for row stride or other -- actually let's avoid callee-saved if possible

	# Actually, to avoid callee-saved, let's compute 8*n on the fly or use a different approach.
	# We can compute 8*n = 8 * rsi. But we need it each iteration. Let's use r12 and r13 as callee-saved.
	# We'll save r12 and r13 on the stack.

	push	r12
	push	r13

	# r12 = 8 * n
	mov	r12, rsi
	shl	r12, 3

	# r11 = n & ~3
	mov	r11, rsi
	and	r11, -4

	# Clear y[0..n-1] = 0
	mov	r10, 0
	jmp	.Lclear_y_vec_test
.Lclear_y_vec_loop:
	vmovupd	(r8, r10, 8), xmm0
	add	r10, 4
.Lclear_y_vec_test:
	cmp	r10, r11
	jge	.Lclear_y_scalar
	jmp	.Lclear_y_vec_loop

.Lclear_y_scalar:
	jmp	.Lclear_y_scalar_test
.Lclear_y_scalar_loop:
	vmovsd	(r8, r10, 8), xmm0
	add	r10, 1
.Lclear_y_scalar_test:
	cmp	r10, rsi
	jge	.Lclear_y_done
	jmp	.Lclear_y_scalar_loop

.Lclear_y_done:
	# rdx = A (current row pointer)
	# r9  = tmp (current tmp pointer)
	# rdi = m (outer loop)

.Lrow_loop:
	test	rdi, rdi
	jle	.Lfinish

	# Dot product: s = sum_{j=0}^{n-1} A[i][j] * x[j]
	vxorpd	ymm0, ymm0, ymm0
	mov	r10, 0
	jmp	.Ldot_vec_test
.Ldot_vec_loop:
	vmovupd	ymm1, (rdx, r10, 8)
	vmovupd	ymm2, (rcx, r10, 8)
	vmulpd	ymm1, ymm1, ymm2
	vaddpd	ymm0, ymm0, ymm1
	add	r10, 4
.Ldot_vec_test:
	cmp	r10, r11
	jge	.Ldot_scalar
	jmp	.Ldot_vec_loop

.Ldot_scalar:
	# Reduce ymm0 to scalar in xmm0
	vextractf128	xmm1, ymm0, 1
	vaddpd	xmm0, xmm0, xmm1
	vshufpd	xmm1, xmm0, 0x1
	vaddpd	xmm0, xmm0, xmm1
	# xmm0[0] = s so far

	# Scalar part of dot product
	jmp	.Ldot_scalar_test
.Ldot_scalar_loop:
	vmovsd	xmm1, (rdx, r10, 8)
	vmovsd	xmm2, (rcx, r10, 8)
	vmulpd	xmm2, xmm1, xmm2
	vaddsd	xmm0, xmm0, xmm2
	add	r10, 1
.Ldot_scalar_test:
	cmp	r10, rsi
	jge	.Ldot_done
	jmp	.Ldot_scalar_loop

.Ldot_done:
	# Store s to tmp[i]
	vmovsd	(r9), xmm0
	add	r9, 8

	# Broadcast s to ymm for y update
	vbroadcastsd	ymm1, -8(r9)

	# Update y[j] += A[i][j] * s
	mov	r10, 0
	jmp	.Lupd_vec_test
.Lupd_vec_loop:
	vmovupd	ymm2, (rdx, r10, 8)
	vmovupd	ymm3, (r8, r10, 8)
	vmulpd	ymm2, ymm2, ymm1
	vaddpd	ymm3, ymm3, ymm2
	vmovupd	(r8, r10, 8), ymm3
	add	r10, 4
.Lupd_vec_test:
	cmp	r10, r11
	jge	.Lupd_scalar
	jmp	.Lupd_vec_loop

.Lupd_scalar:
	jmp	.Lupd_scalar_test
.Lupd_scalar_loop:
	vmovsd	xmm2, (rdx, r10, 8)
	vmovsd	xmm3, (r8, r10, 8)
	vmulpd	xmm2, xmm2, ymm1	# Note: ymm1 is full ymm, but we can use xmm1 for scalar
	vaddsd	xmm3, xmm3, xmm2
	vmovsd	(r8, r10, 8), xmm3
	add	r10, 1
.Lupd_scalar_test:
	cmp	r10, rsi
	jge	.Lrow_done
	jmp	.Lupd_scalar_loop

.Lrow_done:
	# Advance to next row
	add	rdx, r12
	dec	rdi
	jmp	.Lrow_loop

.Lfinish:
	vzeroupper
	pop	r13
	pop	r12
	ret

	.size atax, .-atax
