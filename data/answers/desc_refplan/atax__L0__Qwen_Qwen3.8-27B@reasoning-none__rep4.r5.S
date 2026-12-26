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
	movq	%rsi, %r12
	shlq	$3, %r12

	# r11 = n & ~3 (end of vector part, multiple of 4)
	movq	%rsi, %r11
	andq	$-4, %r11

	# Clear y[0..n-1] = 0.0
	vxorpd	%ymm0, %ymm0, %ymm0

	# Vector part: clear 4 doubles at a time
	movq	$0, %r10
.Lclear_y_vec_loop:
	cmpq	%r11, %r10
	jge	.Lclear_y_vec_done
	vmovupd	%ymm0, (%r8, %r10, 8)
	addq	$4, %r10
	jmp	.Lclear_y_vec_loop
.Lclear_y_vec_done:

	# Scalar part: clear remaining doubles one at a time
.Lclear_y_scalar_loop:
	cmpq	%rsi, %r10
	jge	.Lrow_loop
	vmovsd	%xmm0, (%r8, %r10, 8)
	addq	$1, %r10
	jmp	.Lclear_y_scalar_loop

	# Main row loop
.Lrow_loop:
	testq	%rdi, %rdi
	jle	.Lfinish

	# Dot product: s = sum_{j=0}^{n-1} A[i][j] * x[j]
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	$0, %r10

	# Vector part of dot product
.Ldot_vec_loop:
	cmpq	%r11, %r10
	jge	.Ldot_vec_done
	vmovupd	(%rdx, %r10, 8), %ymm1
	vmovupd	(%rcx, %r10, 8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vec_loop
.Ldot_vec_done:

	# Reduce ymm0 to scalar in xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vshufpd	$0x1, %xmm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	# xmm0[0] now holds the vector-part sum

	# Scalar part of dot product
.Ldot_scalar_loop:
	cmpq	%rsi, %r10
	jge	.Ldot_done
	vmovsd	(%rdx, %r10, 8), %xmm1
	vmovsd	(%rcx, %r10, 8), %xmm2
	vmulpd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$1, %r10
	jmp	.Ldot_scalar_loop

.Ldot_done:
	# Store s to tmp[i]
	vmovsd	%xmm0, (%r9)
	addq	$8, %r9

	# Broadcast s to ymm1 for y update
	vbroadcastsd	-8(%r9), %ymm1

	# Update y[j] += A[i][j] * s
	movq	$0, %r10

	# Vector part of y update
.Lupd_vec_loop:
	cmpq	%r11, %r10
	jge	.Lupd_vec_done
	vmovupd	(%rdx, %r10, 8), %ymm2
	vmovupd	(%r8, %r10, 8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8, %r10, 8)
	addq	$4, %r10
	jmp	.Lupd_vec_loop
.Lupd_vec_done:

	# Scalar part of y update
.Lupd_scalar_loop:
	cmpq	%rsi, %r10
	jge	.Lrow_done
	vmovsd	(%rdx, %r10, 8), %xmm2
	vmovsd	(%r8, %r10, 8), %xmm3
	vmulpd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8, %r10, 8)
	addq	$1, %r10
	jmp	.Lupd_scalar_loop

.Lrow_done:
	# Advance to next row
	addq	%r12, %rdx
	decq	%rdi
	jmp	.Lrow_loop

.Lfinish:
	vzeroupper
	ret

	.size atax, .-atax
