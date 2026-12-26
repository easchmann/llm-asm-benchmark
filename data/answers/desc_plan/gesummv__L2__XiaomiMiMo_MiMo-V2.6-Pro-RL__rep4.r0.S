# gesummv.S
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
# Computes   y[i] = alpha * (sum_j A[i][j]*x[j]) + beta * (sum_j B[i][j]*x[j])
# with A, B stored row-major (n x n).  tmp is scratch and also receives A*x.
#
# GNU as, AT&T syntax, x86-64 System V ABI, AVX / SSE2 only (no AVX-512, no FMA).

	.text
	.globl	gesummv
	.type	gesummv, @function
	.p2align 4
gesummv:
	# Args:
	#   %rdi = n        %xmm0 = alpha      %xmm1 = beta
	#   %rsi = A        %rdx = B           %rcx = tmp
	#   %r8  = x        %r9  = y
	#
	# Live cursors (all caller-saved, no callee-saved register needed):
	#   %rsi -> A row start,  %rdx -> B row start (both advanced by the inner
	#          phases to exactly the next row = +8*n bytes)
	#   %rcx -> tmp[i], %r9 -> y[i], %r11 -> x column cursor
	#   %r10 -> rows remaining, %rax -> inner counter, %rdi = n (constant)
	testq	%rdi, %rdi
	jz	.Ldone
	movq	%rdi, %r10			# row counter = n

	.p2align 4
.Lrow:
	# ---------- initialise per-row accumulators ----------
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
	.p2align 4
.L8:
	vmovupd	(%r11), %ymm2			# x[j+0 .. j+3]
	vmovupd	32(%r11), %ymm3			# x[j+4 .. j+7]
	vmovupd	(%rsi), %ymm4			# A[i][j+0 .. j+3]
	vmovupd	32(%rsi), %ymm5			# A[i][j+4 .. j+7]
	vmovupd	(%rdx), %ymm6			# B[i][j+0 .. j+3]
	vmovupd	32(%rdx), %ymm7			# B[i][j+4 .. j+7]

	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm8, %ymm8
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm9, %ymm9
	vmulpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm10, %ymm10
	vmulpd	%ymm7, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm11, %ymm11

	addq	$64, %rsi
	addq	$64, %rdx
	addq	$64, %r11
	decq	%rax
	jnz	.L8

	.p2align 4
.Lmid:
	# ---------- phase 2: one 4-column block when bit 2 of n is set ----------
	movq	%rdi, %rax
	shrq	$2, %rax
	andl	$1, %eax
	je	.Ltail
	vmovupd	(%r11), %ymm2			# x[j .. j+3]
	vmovupd	(%rsi), %ymm4			# A[i][j .. j+3]
	vmovupd	(%rdx), %ymm6			# B[i][j .. j+3]

	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm8, %ymm8
	vmulpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm10, %ymm10

	addq	$32, %rsi
	addq	$32, %rdx
	addq	$32, %r11

	.p2align 4
.Ltail:
	# ---------- phase 3: 0..3 remaining scalar columns ----------
	movq	%rdi, %rax
	andl	$3, %eax			# q1 = n & 3
	je	.Lreduce
.L1:
	vmovsd	(%r11), %xmm2			# x[j]
	vmovsd	(%rsi), %xmm4			# A[i][j]
	vmovsd	(%rdx), %xmm6			# B[i][j]

	vmulsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm12, %xmm12
	vmulsd	%xmm6, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm13, %xmm13

	addq	$8, %rsi
	addq	$8, %rdx
	addq	$8, %r11
	decq	%rax
	jnz	.L1

	.p2align 4
.Lreduce:
	# ---------- horizontal reduction of the 4-lane accumulators ----------
	vaddpd	%ymm9,  %ymm8,  %ymm8		# accA0 + accA1
	vaddpd	%ymm11, %ymm10, %ymm10		# accB0 + accB1
	vextractf128	$1, %ymm8, %xmm14
	vaddpd	%xmm14, %xmm8, %xmm8
	vhaddpd	%xmm8, %xmm8, %xmm15		# xmm15[0] = reduceA
	vextractf128	$1, %ymm10, %xmm14
	vaddpd	%xmm14, %xmm10, %xmm10
	vhaddpd	%xmm10, %xmm10, %xmm8		# xmm8[0]  = reduceB (accB dead)

	vaddsd	%xmm12, %xmm15, %xmm15		# sA = reduceA + tailSumA
	vaddsd	%xmm13, %xmm8,  %xmm8		# sB = reduceB + tailSumB

	# ---------- stores ----------
	vmovsd	%xmm15, (%rcx)			# tmp[i] = sA
	vmulsd	%xmm0, %xmm15, %xmm15		# alpha * sA   (alpha lives in xmm0)
	vmulsd	%xmm1, %xmm8,  %xmm8		# beta  * sB   (beta  lives in xmm1)
	vaddsd	%xmm8, %xmm15, %xmm15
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
