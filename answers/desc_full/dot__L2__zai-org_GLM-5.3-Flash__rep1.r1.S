	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
# Computes sum of x[i]*y[i] using AVX for the bulk and SSE2 scalar for the tail.
dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0 (all lanes)

	# Main loop: 4 doubles per iteration via AVX
	cmp	$4, %rdi
	jb	.Lscalar

.Lvector:
	vmovupd	(%rsi), %ymm1		# load 4 doubles of x (unaligned ok)
	vmovupd	(%rdx), %ymm2		# load 4 doubles of y (unaligned ok)
	vmulpd	%ymm1, %ymm1, %ymm2	# element-wise product
	vaddpd	%ymm0, %ymm0, %ymm1	# accumulate
	vaddpd	%ymm1, %ymm0, %ymm0	# add into accumulator
	add	$32, %rsi
	add	$32, %rdx
	sub	$4, %rdi
	cmp	$4, %rdi
	jae	.Lvector

	test	%rdi, %rdi
	jz	.Ldone

.Lscalar:
	# Handle remaining 1..3 elements with scalar SSE2
	movsd	(%rsi), %xmm1
	mulsd	(%rdx), %xmm1
	addsd	%xmm1, %xmm0
	add	$8, %rsi
	add	$8, %rdx
	sub	$1, %rdi
	jnz	.Lscalar

.Ldone:
	vzeroupper
	ret

	.size	dot, .-dot
