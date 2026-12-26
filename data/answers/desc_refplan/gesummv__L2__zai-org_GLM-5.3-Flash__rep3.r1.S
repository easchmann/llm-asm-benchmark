# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# y = alpha*A*x + beta*B*x ; tmp holds intermediate A*x.

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
# System V args:  n = %rdi, alpha = %xmm0, beta = %xmm1, A = %rsi, B = %rdx,
#                 tmp = %rcx, x = %r8, y = %r9
# %rax = n & -4 (vector-body bound), %r10 = row index i, %r11 = column index j
# %ymm2 = A partial sums, %ymm3 = B partial sums, %ymm4/%ymm5 = temporaries

	movq	%rdi, %rax		# rax = n
	andq	$-4, %rax		# rax = n & -4 (largest multiple of 4 <= n)

	xorl	%r10d, %r10d		# i = 0
.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# Asum accumulator = 0
	vxorpd	%ymm3, %ymm3, %ymm3	# Bsum accumulator = 0

	xorl	%r11d, %r11d		# j = 0
	cmpq	%rax, %r11
	jae	.Lvec_done
.Lvec_loop:
	vmovupd	(%r8,%r11,8), %ymm4	# x[j..j+3]
	vmovupd	(%rsi,%r11,8), %ymm5	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# accA += Arow * x
	vmovupd	(%rdx,%r11,8), %ymm5	# B[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3	# accB += Brow * x

	addq	$4, %r11
	cmpq	%rax, %r11
	jb	.Lvec_loop

.Lvec_done:
	# Horizontal reduce accA (ymm2 -> xmm2)
	vextractf128	$1, %ymm2, %xmm5
	vaddpd	%xmm5, %xmm2, %xmm2	# upper half onto lower half
	movhlps	%xmm2, %xmm5
	addsd	%xmm5, %xmm2		# lane 0 + lane 1

	# Horizontal reduce accB (ymm3 -> xmm3)
	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	movhlps	%xmm3, %xmm5
	addsd	%xmm5, %xmm3

	# Scalar tail: j from rax while j < n
	cmpq	%rdi, %rax
	jae	.Ltail_done
	movq	%rax, %r11
.Ltail_loop:
	vmovsd	(%rsi,%r11,8), %xmm4	# A[i][j]
	vmulsd	(%r8,%r11,8), %xmm4, %xmm4	# * x[j]
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	(%rdx,%r11,8), %xmm4	# B[i][j]
	vmulsd	(%r8,%r11,8), %xmm4, %xmm4	# * x[j]
	vaddsd	%xmm4, %xmm3, %xmm3
	incq	%r11
	cmpq	%rdi, %r11
	jb	.Ltail_loop
.Ltail_done:

	# tmp[i] = Asum
	vmovsd	%xmm2, (%rcx,%r10,8)
	# y[i] = alpha*Asum + beta*Bsum
	vmulsd	%xmm2, %xmm0, %xmm4
	vmulsd	%xmm3, %xmm1, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)

	# Advance row pointers by 8*n bytes
	leaq	(%rsi,%rdi,8), %rsi
	leaq	(%rdx,%rdi,8), %rdx
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
