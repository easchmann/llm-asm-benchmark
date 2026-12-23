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
	xor	%r10, %r10			# r10 = row index i

.Lrow_loop:
	xor	%r11, %r11			# r11 = column index j
	mov	%rdi, %rax
	and	$-4, %rax			# rax = n & -4 (vector part bound)
	vxorpd	%ymm2, %ymm2, %ymm2		# acc_A = 0
	vxorpd	%ymm3, %ymm3, %ymm3		# acc_B = 0
	jmp	.Lvec_check

.Lvec_body:
	# four-lane partial sums: acc += (A[i][j..j+3]) * (x[j..j+3])
	vmovupd	(%r8,%r11,8), %ymm4		# x[j..j+3]
	vmovupd	(%rsi,%r11,8), %ymm5		# A row j..j+3
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm5		# B row j..j+3
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	add	$4, %r11

.Lvec_check:
	cmp	%rax, %r11
	jb	.Lvec_body

	# scalar remainder: while j < n
	cmp	%rdi, %r11
	jae	.Lreduce
.Ltail_body:
	vmovsd	(%r8,%r11,8), %xmm4		# x[j]
	vmulsd	(%rsi,%r11,8), %xmm4, %xmm5	# A[i][j] * x[j]
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%rdx,%r11,8), %xmm4, %xmm5	# B[i][j] * x[j]
	vaddsd	%xmm5, %xmm3, %xmm3
	add	$1, %r11
	cmp	%rdi, %r11
	jb	.Ltail_body

.Lreduce:
	# reduce acc_A: xmm2 = [a0+a2, a1+a3]
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	# reduce the two lanes to a single scalar in xmm2 lane 0
	vhaddpd	%xmm2, %xmm2, %xmm2
	# reduce acc_B the same way
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3

	# tmp[i] = A-sum
	vmovsd	%xmm2, (%rcx,%r10,8)
	# y[i] = alpha * A-sum + beta * B-sum
	vmulsd	%xmm2, %xmm0, %xmm4
	vmulsd	%xmm3, %xmm1, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)

	# advance A and B row pointers by 8*n bytes
	lea	(%rsi,%rdi,8), %rsi
	lea	(%rdx,%rdi,8), %rdx

	add	$1, %r10
	cmp	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv
