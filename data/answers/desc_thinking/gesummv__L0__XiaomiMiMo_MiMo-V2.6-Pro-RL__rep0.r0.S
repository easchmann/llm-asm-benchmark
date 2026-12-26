# gesummv(n, alpha, beta, A, B, tmp, x, y)
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Registers used:
#   rdi  = x base pointer (constant)
#   rsi  = cursor walking A row by row (rows are contiguous)
#   rdx  = cursor walking B row by row
#   rcx  = &tmp[i]
#   r8   = cursor into x (reset to x at the start of every row)
#   r9   = &y[i]
#   r10  = n (constant)
#   r11  = rows remaining
#   rax  = columns remaining in the current row
#
#   ymm0/ymm1 = column accumulators for row i of A (4 lanes each, 8-wide unroll)
#   ymm2/ymm3 = column accumulators for row i of B
#   xmm10     = scalar leftover accumulator for A (1..3 tail elements)
#   xmm11     = scalar leftover accumulator for B
#   xmm15     = alpha, xmm14 = beta
#
# Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).

	.file	"gesummv.S"
	.text
	.globl	gesummv
	.type	gesummv, @function
	.p2align	4

gesummv:
	vmovapd	%xmm0, %xmm15		# xmm15 = alpha (scalar copy)
	vmovapd	%xmm1, %xmm14		# xmm14 = beta  (scalar copy)

	movq	%rdi, %r10		# r10 = n
	movq	%r8, %rdi		# rdi = x base pointer
	movq	%r10, %r11		# r11 = rows remaining

.Lrow:
	# rsi: A row cursor, rdx: B row cursor, r8: x cursor,
	# rcx: &tmp[i], r9: &y[i]
	movq	%r10, %rax		# columns left in this row
	movq	%rdi, %r8		# restart x cursor

	vpxor	%xmm0, %xmm0, %xmm0	# accA0 = 0
	vpxor	%xmm1, %xmm1, %xmm1	# accA1 = 0
	vpxor	%xmm2, %xmm2, %xmm2	# accB0 = 0
	vpxor	%xmm3, %xmm3, %xmm3	# accB1 = 0
	vpxor	%xmm10, %xmm10, %xmm10	# tail accA = 0
	vpxor	%xmm11, %xmm11, %xmm11	# tail accB = 0

	cmpq	$8, %rax
	jb	.Lloop4

	.p2align	4
.Lloop8:				# process 8 columns at a time
	vmovupd	(%r8), %ymm4		# x[j .. j+3]
	vmovupd	32(%r8), %ymm5		# x[j+4 .. j+7]
	vmovupd	(%rsi), %ymm6		# A[i, j .. j+3]
	vmovupd	32(%rsi), %ymm7		# A[i, j+4 .. j+7]
	vmulpd	%ymm6, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm7, %ymm5, %ymm7
	vaddpd	%ymm7, %ymm1, %ymm1
	vmovupd	(%rdx), %ymm8		# B[i, j .. j+3]
	vmovupd	32(%rdx), %ymm9		# B[i, j+4 .. j+7]
	vmulpd	%ymm8, %ymm4, %ymm8
	vaddpd	%ymm8, %ymm2, %ymm2
	vmulpd	%ymm9, %ymm5, %ymm9
	vaddpd	%ymm9, %ymm3, %ymm3
	addq	$64, %rsi
	addq	$64, %rdx
	addq	$64, %r8
	subq	$8, %rax
	cmpq	$8, %rax
	jae	.Lloop8

.Lloop4:				# process 4 columns at a time
	cmpq	$4, %rax
	jb	.Lloop1
	vmovupd	(%r8), %ymm4
	vmovupd	(%rsi), %ymm6
	vmulpd	%ymm6, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmovupd	(%rdx), %ymm8
	vmulpd	%ymm8, %ymm4, %ymm8
	vaddpd	%ymm8, %ymm2, %ymm2
	addq	$32, %rsi
	addq	$32, %rdx
	addq	$32, %r8
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lloop4

.Lloop1:				# scalar leftovers (0..3 elements)
	testq	%rax, %rax
	jz	.Lreduce
	vmovsd	(%r8), %xmm4		# x[j]
	vmovsd	(%rsi), %xmm6		# A[i,j]
	vmulsd	%xmm6, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm10, %xmm10
	vmovsd	(%rdx), %xmm8		# B[i,j]
	vmulsd	%xmm8, %xmm4, %xmm8
	vaddsd	%xmm8, %xmm11, %xmm11
	addq	$8, %rsi
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rax
	jnz	.Lloop1

.Lreduce:
	# ---- sum of B row elements ---------------------------------
	vaddpd	%ymm3, %ymm2, %ymm2		# 4 partial sums
	vhaddpd	%ymm2, %ymm2, %ymm12		# [b01,b01,b23,b23]
	vextractf128 $1, %ymm12, %xmm13		# xmm13[0] = b23
	vaddsd	%xmm13, %xmm12, %xmm12		# b01 + b23
	vaddsd	%xmm11, %xmm12, %xmm12		# + scalar leftovers
	# xmm12[0] = y[i] accumulated value

	# ---- sum of A row elements ---------------------------------
	vaddpd	%ymm1, %ymm0, %ymm0		# 4 partial sums
	vhaddpd	%ymm0, %ymm0, %ymm1		# [a01,a01,a23,a23]
	vextractf128 $1, %ymm1, %xmm13		# xmm13[0] = a23
	vaddsd	%xmm13, %xmm1, %xmm1		# a01 + a23
	vaddsd	%xmm10, %xmm1, %xmm1		# + scalar leftovers
	# xmm1[0] = tmp[i] accumulated value

	vmovsd	%xmm1, (%rcx)			# tmp[i] = sumA

	vmulsd	%xmm15, %xmm1, %xmm1		# alpha * tmp[i]
	vmulsd	%xmm14, %xmm12, %xmm12		# beta  * y[i]
	vaddsd	%xmm12, %xmm1, %xmm1
	vmovsd	%xmm1, (%r9)			# y[i] = alpha*tmp[i] + beta*y[i]

	addq	$8, %rcx
	addq	$8, %r9
	decq	%r11
	jnz	.Lrow

	vzeroupper
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
