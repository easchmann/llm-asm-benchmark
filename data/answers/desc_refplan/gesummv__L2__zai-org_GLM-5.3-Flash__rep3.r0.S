# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
# y = alpha*A*x + beta*B*x ; tmp holds A*x as scratch.

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
# System V args:  n = rdi, alpha = xmm0, beta = xmm1, A = rsi, B = rdx,
#                  tmp = rcx, x = r8, y = r9
# Plan registers:  r10 = row index i, r11 = column index j,
#                  rax = n & -4 (vector-body bound)
#                  ymm2 = A partial sums, ymm3 = B partial sums,
#                  ymm4/ymm5 = temporaries

	mov	rax, rdi		# rax = n
	and	rax, -4			# rax = n & -4  (multiple-of-4 part)

	xor	r10, r10		# i = 0
.Lrow_loop:
	vxorpd	ymm2, ymm2, ymm2	# Asum accumulators = 0
	vxorpd	ymm3, ymm3, ymm3

	xor	r11, r11		# j = 0
	cmp	r11, rax
	jae	.Lvec_done
.Lvec_loop:
	vmovupd	ymm4, [r8 + r11*8]	# x0..x3
	vmovupd	ymm5, [rsi + r11*8]	# A[i][j..j+3]
	vmulpd	ymm5, ymm5, ymm4
	vaddpd	ymm2, ymm2, ymm5	# accA += Arow * x
	vmovupd	ymm5, [rdx + r11*8]	# B[i][j..j+3]
	vmulpd	ymm5, ymm5, ymm4
	vaddpd	ymm3, ymm3, ymm5	# accB += Brow * x

	add	r11, 4
	cmp	r11, rax
	jb	.Lvec_loop

.Lvec_done:
	# Horizontal reduce accA (ymm2 -> xmm2) and accB (ymm3 -> xmm3)
	vextractf128 xmm5, ymm2, 1
	vaddpd	xmm2, xmm2, xmm5	# upper half onto lower half
	movhlps	xmm5, xmm2
	addsd	xmm2, xmm5		# lane 0 + lane 1

	vextractf128 xmm5, ymm3, 1
	vaddpd	xmm3, xmm3, xmm5
	movhlps	xmm5, xmm3
	addsd	xmm3, xmm5

	# Scalar tail: j from rax while j < n  (rdi holds n)
	cmp	rax, rdi
	jae	.Ltail_done
	mov	r11, rax
	leaq	8(%rax), %r11
	subq	$8, %rsi
	subq	$8, %rdx
.Ltail_loop:
	vmovsd	xmm4, [rsi + r11*8 + 8]
	vmulsd	xmm4, xmm4, [r8 + r11*8]
	vaddsd	xmm2, xmm2, xmm4
	vmovsd	xmm4, [rdx + r11*8 + 8]
	vmulsd	xmm4, xmm4, [r8 + r11*8]
	vaddsd	xmm3, xmm3, xmm4
	inc	r11
	cmp	r11, rdi
	jb	.Ltail_loop
	addq	$8, %rsi
	addq	$8, %rdx
.Ltail_done:

	# tmp[i] = Asum
	vmovsd	[rcx + r10*8], xmm2
	# y[i] = alpha*Asum + beta*Bsum
	vmulsd	xmm4, xmm0, xmm2
	vmulsd	xmm5, xmm1, xmm3
	vaddsd	xmm4, xmm4, xmm5
	vmovsd	[r9 + r10*8], xmm4

	# Advance row pointers by 8*n bytes
	lea	rsi, [rsi + rdi*8]
	lea	rdx, [rdx + rdi*8]
	inc	r10
	cmp	r10, rdi
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
