/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta
 *   rsi = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y
 *
 * Computes for each row i:
 *   sA      = sum_j A[i][j]*x[j]      (also stored in tmp[i])
 *   sB      = sum_j B[i][j]*x[j]
 *   y[i]    = alpha*sA + beta*sB
 *
 * Inner loop processes 8 elements at a time with 4-wide AVX vectors and
 * two independent accumulators per matrix (good ILP, no FMA used, so the
 * classic IEEE mul/add rounding order is preserved).
 */

	.text
	.globl	gesummv
	.p2align	4
	.type	gesummv, @function
gesummv:
	pushq	%r12
	pushq	%r13

	movq	%rdi, %r12			# r12 = n
	leaq	(,%rdi,8), %r13			# r13 = 8*n  (row stride, bytes)
	movq	%rdi, %r10
	andq	$-8, %r10			# r10 = n & ~7 (vectorized length)
	vmovapd	%xmm0, %xmm14			# xmm14 = alpha
	vmovapd	%xmm1, %xmm15			# xmm15 = beta
	leaq	(%r9,%r13), %r11		# r11 = end of y

	.p2align	4
.Lrow:
	vpxor	%ymm6, %ymm6, %ymm6		# acc A, low  4 lanes
	vpxor	%ymm7, %ymm7, %ymm7		# acc A, high 4 lanes
	vpxor	%ymm8, %ymm8, %ymm8		# acc B, low  4 lanes
	vpxor	%ymm9, %ymm9, %ymm9		# acc B, high 4 lanes
	vxorpd	%xmm10, %xmm10, %xmm10		# scalar tail sum (A)
	vxorpd	%xmm11, %xmm11, %xmm11		# scalar tail sum (B)

	xorl	%eax, %eax			# j = 0

	cmpq	%r10, %rax
	jae	.Ltailtest

	.p2align	4
.Lvec:
	vmovupd	(%r8,%rax,8), %ymm0		# x[j:j+3]
	vmovupd	32(%r8,%rax,8), %ymm1		# x[j+4:j+7]
	vmovupd	(%rsi,%rax,8), %ymm2		# A[i][j:j+3]
	vmovupd	32(%rsi,%rax,8), %ymm3		# A[i][j+4:j+7]
	vmovupd	(%rdx,%rax,8), %ymm4		# B[i][j:j+3]
	vmovupd	32(%rdx,%rax,8), %ymm5		# B[i][j+4:j+7]

	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm7, %ymm7
	vmulpd	%ymm0, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm8, %ymm8
	vmulpd	%ymm1, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm9, %ymm9

	addq	$8, %rax
	cmpq	%r10, %rax
	jb	.Lvec

.Ltailtest:
	cmpq	%r12, %rax
	jae	.Lreduce

	.p2align	4
.Ltail:
	vmovsd	(%r8,%rax,8), %xmm0		# x[j]
	vmovsd	(%rsi,%rax,8), %xmm2		# A[i][j]
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm10, %xmm10
	vmovsd	(%rdx,%rax,8), %xmm3		# B[i][j]
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm11, %xmm11
	addq	$1, %rax
	cmpq	%r12, %rax
	jb	.Ltail

.Lreduce:
	# ---- horizontal sum of the A accumulators -> xmm13 ----
	vaddpd	%ymm7, %ymm6, %ymm6
	vextractf128 $1, %ymm6, %xmm1
	vaddpd	%xmm6, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm13		# sum of the 8 vector elements
	vaddsd	%xmm10, %xmm13, %xmm13		# plus scalar tail

	# ---- horizontal sum of the B accumulators -> xmm12 ----
	vaddpd	%ymm9, %ymm8, %ymm8
	vextractf128 $1, %ymm8, %xmm1
	vaddpd	%xmm8, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm12
	vaddsd	%xmm11, %xmm12, %xmm12

	# ---- combine and store ----
	vmovsd	%xmm13, (%rcx)			# tmp[i] = (Ax)_i
	vmulsd	%xmm14, %xmm13, %xmm0		# alpha * (Ax)_i
	vmulsd	%xmm15, %xmm12, %xmm1		# beta  * (Bx)_i
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9)			# y[i]

	addq	$8, %r9				# next output element
	addq	$8, %rcx			# next tmp element
	addq	%r13, %rsi			# next row of A
	addq	%r13, %rdx			# next row of B
	cmpq	%r11, %r9
	jb	.Lrow

	vzeroupper
	popq	%r13
	popq	%r12
	ret

	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
