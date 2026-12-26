# gesummv.S
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
# Computes  y[i] = alpha*(sum_j A[i][j]*x[j]) + beta*(sum_j B[i][j]*x[j])
# with A and B stored row-major (n x n).  tmp is scratch (it receives A*x).
#
# GNU assembler, AT&T syntax, x86-64 System V ABI.  Uses AVX (256-bit packed
# doubles) plus VEX scalar doubles.  No AVX-512, no FMA, no calls.

	.text
	.globl	gesummv
	.type	gesummv, @function
	.p2align	4
gesummv:
	# Arguments:
	#   %rdi = n        %xmm0 = alpha     %xmm1 = beta
	#   %rsi = A        %rdx = B          %rcx = tmp
	#   %r8  = x        %r9  = y
	#
	# Cursors (all caller-saved; no callee-saved register is used):
	#   %rsi -> row of A, %rdx -> row of B (advanced by the inner phases by
	#          exactly 8*n bytes, so they land on the next row)
	#   %rcx -> tmp[i], %r9 -> y[i], %r11 -> current column of x
	#   %r10 -> rows remaining, %rax -> inner counter, %rdi = n (constant)
	testq	%rdi, %rdi
	jz	.Ldone
	movq	%rdi, %r10			# rows remaining = n

	.p2align	4
.Lrow:
	# ---------- per-row accumulators ----------
	vxorpd	%ymm8,  %ymm8,  %ymm8		# accA0 (cols j..j+3)
	vxorpd	%ymm9,  %ymm9,  %ymm9		# accA1 (cols j+4..j+7)
	vxorpd	%ymm10, %ymm10, %ymm10		# accB0
	vxorpd	%ymm11, %ymm11, %ymm11		# accB1
	vxorpd	%xmm12, %xmm12, %xmm12		# tailSumA
	vxorpd	%xmm13, %xmm13, %xmm13		# tailSumB
	movq	%r8, %r11			# x cursor at column 0

	# ---------- phase 1: 8 columns per iteration ----------
	movq	%rdi, %rax
	shrq	$3, %rax			# q8 = n / 8
	je	.Lmid
	.p2align	4
.L8:
	vmovupd	(%r11), %ymm2			# x[j+0 .. j+3]
	vmovupd	32(%r11), %ymm3			# x[j+4 .. j+7]
	vmovupd	(%rsi), %ymm4			# A[i][j+0 .. j+3]
	vmovupd	32(%rsi), %ymm5			# A[i][j+4 .. j+7]
	vmovupd	(%rdx), %ymm6			# B[i][j+0 .. j+3]
	vmovupd	32(%rdx), %ymm7			# B[i][j+4 .. j+7]

	# Products go into the (already dead) A/B registers so that the x
	# chunks in ymm2/ymm3 survive for the B multiplication.
	vmulpd	%ymm2, %ymm4, %ymm4		# A0 * x0
	vmulpd	%ymm3, %ymm5, %ymm5		# A1 * x1
	vmulpd	%ymm2, %ymm6, %ymm6		# B0 * x0
	vmulpd	%ymm3, %ymm7, %ymm7		# B1 * x1
	vaddpd	%ymm4, %ymm8,  %ymm8
	vaddpd	%ymm5, %ymm9,  %ymm9
	vaddpd	%ymm6, %ymm10, %ymm10
	vaddpd	%ymm7, %ymm11, %ymm11

	addq	$64, %rsi
	addq	$64, %rdx
	addq	$64, %r11
	decq	%rax
	jnz	.L8

	.p2align	4
.Lmid:
	# ---------- phase 2: one 4-column block when bit 2 of n is set ----------
	movq	%rdi, %rax
	shrq	$2, %rax
	andl	$1, %eax
	je	.Ltail
	vmovupd	(%r11), %ymm2			# x[j .. j+3]
	vmovupd	(%rsi), %ymm4			# A[i][j .. j+3]
	vmovupd	(%rdx), %ymm6			# B[i][j .. j+3]
	vmulpd	%ymm2, %ymm4, %ymm4		# A * x
	vmulpd	%ymm2, %ymm6, %ymm6		# B * x
	vaddpd	%ymm4, %ymm8,  %ymm8
	vaddpd	%ymm6, %ymm10, %ymm10

	addq	$32, %rsi
	addq	$32, %rdx
	addq	$32, %r11

	.p2align	4
.Ltail:
	# ---------- phase 3: 0..3 remaining scalar columns ----------
	movq	%rdi, %rax
	andl	$3, %eax			# q1 = n & 3
	je	.Lreduce
	.p2align	4
.L1:
	vmovsd	(%r11), %xmm2			# x[j]
	vmovsd	(%rsi), %xmm4			# A[i][j]
	vmovsd	(%rdx), %xmm6			# B[i][j]
	vmulsd	%xmm2, %xmm4, %xmm4		# A * x
	vmulsd	%xmm2, %xmm6, %xmm6		# B * x
	vaddsd	%xmm4, %xmm12, %xmm12
	vaddsd	%xmm6, %xmm13, %xmm13

	addq	$8, %rsi
	addq	$8, %rdx
	addq	$8, %r11
	decq	%rax
	jnz	.L1

	.p2align	4
.Lreduce:
	# ---------- reduce the two 4-lane accumulators to scalars ----------
	vaddpd	%ymm9,  %ymm8,  %ymm8		# accA0 + accA1
	vaddpd	%ymm11, %ymm10, %ymm10		# accB0 + accB1
	vextractf128	$1, %ymm8, %xmm14
	vaddpd	%xmm14, %xmm8, %xmm8
	vhaddpd	%xmm8, %xmm8, %xmm15		# xmm15 = reduce(A*x)
	vextractf128	$1, %ymm10, %xmm14
	vaddpd	%xmm14, %xmm10, %xmm10
	vhaddpd	%xmm10, %xmm10, %xmm10		# xmm10 = reduce(B*x)

	vaddsd	%xmm12, %xmm15, %xmm15		# sA = reduce(Ax) + tailA
	vaddsd	%xmm13, %xmm10, %xmm10		# sB = reduce(Bx) + tailB

	# ---------- stores ----------
	vmovsd	%xmm15, (%rcx)			# tmp[i] = sA = A*x
	vmulsd	%xmm0, %xmm15, %xmm15		# alpha * sA
	vmulsd	%xmm1, %xmm10, %xmm10		# beta  * sB
	vaddsd	%xmm10, %xmm15, %xmm15
	vmovsd	%xmm15, (%r9)			# y[i]

	addq	$8, %rcx
	addq	$8, %r9
	decq	%r10
	jnz	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
