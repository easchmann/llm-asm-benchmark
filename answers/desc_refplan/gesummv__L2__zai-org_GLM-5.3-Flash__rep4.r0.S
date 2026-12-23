# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# y = alpha * A x + beta * B x
#
# System V AMD64: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx,
#                 tmp=rcx, x=r8, y=r9
#
# A and B are n x n row-major; y is written (not accumulated). tmp is used
# as scratch for the intermediate vector A x.

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	xor	r10, r10			# r10 = row index i

.Lrow_loop:
	xor	r11, r11			# r11 = column index j
	mov	rax, rdi
	and	rax, -4				# rax = n & -4 (vector part bound)
	vxorpd	ymm2, ymm2, ymm2		# acc_A = 0
	vxorpd	ymm3, ymm3, ymm3		# acc_B = 0
	jmp	.Lvec_check

.Lvec_body:
	# four-lane partial sums: acc += (A[i][j..j+3]) * (x[j..j+3])
	vmovupd	ymm4, [r8 + r11*8]		# x[j..j+3]
	vmovupd	ymm5, [rsi + r11*8]		# A row j..j+3
	vmulpd	ymm5, ymm5, ymm4
	vaddpd	ymm2, ymm2, ymm5
	vmovupd	ymm5, [rdx + r11*8]		# B row j..j+3
	vmulpd	ymm5, ymm5, ymm4
	vaddpd	ymm3, ymm3, ymm5
	add	r11, 4

.Lvec_check:
	cmp	r11, rax
	jb	.Lvec_body

	# scalar remainder: while j < n
	cmp	r11, rdi
	jae	.Lreduce
.Ltail_body:
	vmovsd	xmm4, [r8 + r11*8]		# x[j]
	vmulsd	xmm5, xmm4, [rsi + r11*8]	# A[i][j] * x[j]
	vaddsd	xmm2, xmm2, xmm5
	vmulsd	xmm5, xmm4, [rdx + r11*8]	# B[i][j] * x[j]
	vaddsd	xmm3, xmm3, xmm5
	add	r11, 1
	cmp	r11, rdi
	jb	.Ltail_body

.Lreduce:
	# reduce acc_A: xmm2 = [a0+a2, a1+a3]
	vextractf128 xmm4, ymm2, 1
	vaddpd	xmm2, xmm2, xmm4
	# reduce the two lanes to a single scalar in xmm2 lane 0
	vhaddpd	xmm2, xmm2, xmm2
	# reduce acc_B the same way
	vextractf128 xmm4, ymm3, 1
	vaddpd	xmm3, xmm3, xmm4
	vhaddpd	xmm3, xmm3, xmm3

	# tmp[i] = A-sum
	vmovsd	[rcx + r10*8], xmm2
	# y[i] = alpha * A-sum + beta * B-sum
	vmulsd	xmm4, xmm0, xmm2
	vmulsd	xmm5, xmm1, xmm3
	vaddsd	xmm4, xmm4, xmm5
	vmovsd	[r9 + r10*8], xmm4

	# advance A and B row pointers by 8*n bytes
	lea	rsi, [rsi + rdi*8]
	lea	rdx, [rdx + rdi*8]

	add	r10, 1
	cmp	r10, rdi
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv
