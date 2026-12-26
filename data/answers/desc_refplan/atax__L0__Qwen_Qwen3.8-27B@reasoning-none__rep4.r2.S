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

	# r12 = 8 * n (row stride in bytes)
	mov	r12, rsi
	shl	r12, 3

	# r11 = n & ~3 (end of vector part, multiple of 4)
	mov	r11, rsi
	and	r11, -4

	# Clear y[0..n-1] = 0.0
	vxorpd	ymm0, ymm0, ymm0

	# Vector part: clear 4 doubles at a time
	mov	r10, 0
	jmp	.Lclear_y_vec_test
.Lclear_y_vec_loop:
	vmovupd	(r8, r10, 8), ymm0
	add	r10, 4
.Lclear_y_vec_test:
	cmp	r10, r11
	jl	.Lclear_y_vec_loop

	# Scalar part: clear remaining doubles one at a time
.Lclear_y_scalar:
	cmp	r10, rsi
	jge	.Lrow_loop

.Lclear_y_scalar_loop:
	vmovsd	(r8, r10, 8), xmm0
	add	r10, 1
	cmp	r10, rsi
	jl	.Lclear_y_scalar_loop

	# Main row loop
.Lrow_loop:
	test	rdi, rdi
	jle	.Lfinish

	# Dot product: s = sum_{j=0}^{n-1} A[i][j] * x[j]
	vxorpd	ymm0, ymm0, ymm0
	mov	r10, 0

	# Vector part of dot product
	jmp	.Ldot_vec_test
.Ldot_vec_loop:
	vmovupd	ymm1, (rdx, r10, 8)
	vmovupd	ymm2, (rcx, r10, 8)
	vmulpd	ymm1, ymm1, ymm2
	vaddpd	ymm0, ymm0, ymm1
	add	r10, 4
.Ldot_vec_test:
	cmp	r10, r11
	jl	.Ldot_vec_loop

	# Reduce ymm0 to scalar in xmm0
	vextractf128	xmm1, ymm0, 1
	vaddpd	xmm0, xmm0, xmm1
	vshufpd	xmm1, xmm0, 0x1
	vaddpd	xmm0, xmm0, xmm1
	# xmm0[0] now holds the vector-part sum

	# Scalar part of dot product
.Ldot_scalar:
	cmp	r10, rsi
	jge	.Ldot_done

.Ldot_scalar_loop:
	vmovsd	xmm1, (rdx, r10, 8)
	vmovsd	xmm2, (rcx, r10, 8)
	vmulpd	xmm2, xmm1, xmm2
	vaddsd	xmm0, xmm0, xmm2
	add	r10, 1
	cmp	r10, rsi
	jl	.Ldot_scalar_loop

.Ldot_done:
	# Store s to tmp[i]
	vmovsd	(r9), xmm0
	add	r9, 8

	# Broadcast s to ymm1 for y update
	vbroadcastsd	ymm1, -8(r9)

	# Update y[j] += A[i][j] * s
	mov	r10, 0

	# Vector part of y update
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
	jl	.Lupd_vec_loop

	# Scalar part of y update
.Lupd_scalar:
	cmp	r10, rsi
	jge	.Lrow_done

.Lupd_scalar_loop:
	vmovsd	xmm2, (rdx, r10, 8)
	vmovsd	xmm3, (r8, r10, 8)
	vmulpd	xmm2, xmm2, xmm1
	vaddsd	xmm3, xmm3, xmm2
	vmovsd	(r8, r10, 8), xmm3
	add	r10, 1
	cmp	r10, rsi
	jl	.Lupd_scalar_loop

.Lrow_done:
	# Advance to next row
	add	rdx, r12
	dec	rdi
	jmp	.Lrow_loop

.Lfinish:
	vzeroupper
	ret

	.size atax, .-atax
