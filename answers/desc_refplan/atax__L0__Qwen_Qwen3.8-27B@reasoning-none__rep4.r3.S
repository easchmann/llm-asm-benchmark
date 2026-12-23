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
	movq	r12, rsi
	shlq	$3, r12

	# r11 = n & ~3 (end of vector part, multiple of 4)
	movq	r11, rsi
	andq	$-4, r11

	# Clear y[0..n-1] = 0.0
	vxorpd	ymm0, ymm0, ymm0

	# Vector part: clear 4 doubles at a time
	movq	r10, $0
.Lclear_y_vec_loop:
	cmpq	r10, r11
	jge	.Lclear_y_vec_done
	vmovupd	ymm0, (r8, r10, 8)
	addq	r10, $4
	jmp	.Lclear_y_vec_loop
.Lclear_y_vec_done:

	# Scalar part: clear remaining doubles one at a time
.Lclear_y_scalar_loop:
	cmpq	r10, rsi
	jge	.Lrow_loop
	vmovsd	xmm0, (r8, r10, 8)
	addq	r10, $1
	jmp	.Lclear_y_scalar_loop

	# Main row loop
.Lrow_loop:
	testq	rdi, rdi
	jle	.Lfinish

	# Dot product: s = sum_{j=0}^{n-1} A[i][j] * x[j]
	vxorpd	ymm0, ymm0, ymm0
	movq	r10, $0

	# Vector part of dot product
.Ldot_vec_loop:
	cmpq	r10, r11
	jge	.Ldot_vec_done
	vmovupd	ymm1, (rdx, r10, 8)
	vmovupd	ymm2, (rcx, r10, 8)
	vmulpd	ymm1, ymm1, ymm2
	vaddpd	ymm0, ymm0, ymm1
	addq	r10, $4
	jmp	.Ldot_vec_loop
.Ldot_vec_done:

	# Reduce ymm0 to scalar in xmm0
	vextractf128	xmm1, ymm0, 1
	vaddpd	xmm0, xmm0, xmm1
	vshufpd	$1, xmm0, xmm1
	vaddpd	xmm0, xmm0, xmm1
	# xmm0[0] now holds the vector-part sum

	# Scalar part of dot product
.Ldot_scalar_loop:
	cmpq	r10, rsi
	jge	.Ldot_done
	vmovsd	xmm1, (rdx, r10, 8)
	vmovsd	xmm2, (rcx, r10, 8)
	vmulpd	xmm2, xmm1, xmm2
	vaddsd	xmm0, xmm0, xmm2
	addq	r10, $1
	jmp	.Ldot_scalar_loop

.Ldot_done:
	# Store s to tmp[i]
	vmovsd	(r9), xmm0
	addq	r9, $8

	# Broadcast s to ymm1 for y update
	vbroadcastsd	ymm1, -8(r9)

	# Update y[j] += A[i][j] * s
	movq	r10, $0

	# Vector part of y update
.Lupd_vec_loop:
	cmpq	r10, r11
	jge	.Lupd_vec_done
	vmovupd	ymm2, (rdx, r10, 8)
	vmovupd	ymm3, (r8, r10, 8)
	vmulpd	ymm2, ymm2, ymm1
	vaddpd	ymm3, ymm3, ymm2
	vmovupd	(r8, r10, 8), ymm3
	addq	r10, $4
	jmp	.Lupd_vec_loop
.Lupd_vec_done:

	# Scalar part of y update
.Lupd_scalar_loop:
	cmpq	r10, rsi
	jge	.Lrow_done
	vmovsd	xmm2, (rdx, r10, 8)
	vmovsd	xmm3, (r8, r10, 8)
	vmulpd	xmm2, xmm2, xmm1
	vaddsd	xmm3, xmm3, xmm2
	vmovsd	(r8, r10, 8), xmm3
	addq	r10, $1
	jmp	.Lupd_scalar_loop

.Lrow_done:
	# Advance to next row
	addq	rdx, r12
	decq	rdi
	jmp	.Lrow_loop

.Lfinish:
	vzeroupper
	ret

	.size atax, .-atax
