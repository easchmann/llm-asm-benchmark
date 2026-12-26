# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B, double *tmp,
#               const double *x, double *y)
#
# System V AMD64: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx,
#                 tmp=rcx, x=r8, y=r9
#
# One pass per row: dotA = sum_j A[i][j]*x[j], dotB = sum_j B[i][j]*x[j]
# y[i] = alpha*dotA + beta*dotB, tmp[i] = dotA.
# AVX (256-bit) vector kernel with a scalar tail; no FMA, no AVX-512.

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%r12
	pushq	%r13
	pushq	%r15

	# rdi: n (kept), xmm0: alpha (kept), xmm1: beta (kept)
	movq	%rcx, %r12		# r12 = running pointer into tmp
	movq	%r9, %r13		# r13 = running pointer into y
	movq	%rdi, %rcx
	andq	$-4, %rcx		# rcx = vecLimit = n & ~3
	movq	%rdi, %r15
	andq	$3, %r15		# r15 = tail count = n & 3
	xorl	%r11d, %r11d		# r11 = row index i = 0

	# rsi/rdx/r8 run through A, B, x linearly: each row consumes exactly
	# n elements, so the pointers are already positioned at the next row
	# after each outer iteration. No i*n+j index math needed.
.Lrow_loop:
	vxorps	%ymm3, %ymm3, %ymm3	# accA: 4-lane partial sums for A row
	vxorps	%ymm4, %ymm4, %ymm4	# accB: 4-lane partial sums for B row

	testq	%rcx, %rcx
	je	.Lprep_tail		# vecLimit == 0 (n < 4): skip vector loop
	xorl	%r10d, %r10d		# j = 0
.Lvec_loop:
	vmovupd	(%r8), %ymm2		# x[j..j+3]
	vmovupd	(%rsi), %ymm5		# A[i][j..j+3]
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	vmovupd	(%rdx), %ymm7		# B[i][j..j+3]
	vmulpd	%ymm2, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm4, %ymm4
	addq	$32, %rsi
	addq	$32, %rdx
	addq	$32, %r8
	addq	$4, %r10
	cmpq	%rcx, %r10		# j < vecLimit?
	jb	.Lvec_loop

.Lprep_tail:
	# Reset the tail accumulators (loads above clobbered ymm5/ymm7 low
	# lanes; zeroing here also covers the vector-loop-skipped path).
	vxorps	%xmm5, %xmm5, %xmm5	# tail accA
	vxorps	%xmm6, %xmm6, %xmm6	# tail accB
	testq	%r15, %r15
	je	.Lreduce
	movq	%r15, %rax
.Ltail_loop:
	vmovsd	(%rsi), %xmm7		# A element (scalar, 8 bytes)
	vmulsd	(%r8), %xmm7, %xmm7	# * x element
	vaddsd	%xmm7, %xmm5, %xmm5
	vmovsd	(%rdx), %xmm7		# B element
	vmulsd	(%r8), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	addq	$8, %rsi
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rax
	jne	.Ltail_loop

.Lreduce:
	# Horizontal reduction of the 4 lane partial sums into a scalar.
	vextractf128	$1, %ymm3, %xmm7	# lanes d2,d3
	vaddpd	%xmm7, %xmm3, %xmm3		# (d0+d2, d1+d3)
	vhaddpd	%xmm3, %xmm3, %xmm3		# lane0 = d0+d1+d2+d3
	vaddsd	%xmm5, %xmm3, %xmm3		# fold in tail -> dotA

	vextractf128	$1, %ymm4, %xmm7
	vaddpd	%xmm7, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm6, %xmm4, %xmm4		# -> dotB

	vmovsd	%xmm3, (%r12)			# tmp[i] = dotA (unscaled)
	vmulsd	%xmm0, %xmm3, %xmm3		# alpha * dotA
	vmulsd	%xmm1, %xmm4, %xmm4		# beta * dotB
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13)			# y[i]

	addq	$8, %r12
	addq	$8, %r13
	incq	%r11
	cmpq	%rdi, %r11		# i < n?
	jb	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r13
	popq	%r12
	ret
	.size	gesummv, .-gesummv
