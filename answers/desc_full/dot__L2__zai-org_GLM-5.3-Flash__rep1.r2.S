	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
#
# Computes sum of x[i]*y[i]. AVX processes 4 doubles per iteration,
# an SSE2 scalar loop handles the remaining 1..3 elements. Since the
# vector accumulator holds 4 partial lane sums, a horizontal
# reduction is performed at the end to produce the scalar result.
dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0 (all lanes)

	cmp	$4, %rdi
	jb	.Lscalar

.Lvector:
	vmovupd	(%rsi), %ymm1		# load 4 doubles of x (unaligned ok)
	vmovupd	(%rdx), %ymm2		# load 4 doubles of y (unaligned ok)
	vmulpd	%ymm2, %ymm1, %ymm1	# ymm1 = x[i..i+3] * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate into lane sums
	add	$32, %rsi
	add	$32, %rdx
	sub	$4, %rdi
	cmp	$4, %rdi
	jae	.Lvector

	test	%rdi, %rdi
	jz	.Lhsum

.Lscalar:
	# Handle remaining 1..3 elements with scalar SSE2.
	movsd	(%rsi), %xmm1
	mulsd	(%rdx), %xmm1
	addsd	%xmm1, %xmm0		# adds into lane 0
	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jnz	.Lscalar

.Lhsum:
	# Horizontal reduction of the 4 lane sums in ymm0.
	vextractf128 $1, %ymm0, %xmm1	# xmm1 = lanes 2,3
	vaddpd	%xmm1, %xmm0, %xmm0	# lane0 = l0+l2, lane1 = l1+l3
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1 = lane1 in both halves
	addsd	%xmm1, %xmm0		# total sum in xmm0 low qword

	vzeroupper
	ret

	.size	dot, .-dot
