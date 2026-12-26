	.text
	.globl	dot
	.type	dot, @function
	.align	16

/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: n = %rdi, x = %rsi, y = %rdx, return value in %xmm0
 *
 * Strategy:
 *   - main loop: 8 doubles per iteration (two ymm vectors), two accumulators
 *   - remainder: one 4-element vector chunk if 4 or more elements left
 *   - last 0..3 elements: scalar (fully tail-safe, no out-of-bounds access)
 *   - horizontal reduction of the vector accumulators + scalar tail
 */
dot:
	.cfi_startproc

	vxorpd	%ymm0, %ymm0, %ymm0		# accumulator A (4 doubles)
	vxorpd	%ymm1, %ymm1, %ymm1		# accumulator B (4 doubles)
	vxorpd	%xmm5, %xmm5, %xmm5		# scalar tail accumulator

	mov	%rdi, %r8			# n
	and	$7, %r8				# tail count = n % 8
	shr	$3, %rdi			# blocks of 8 elements
	je	.Lremain

	.align	16
.Lloop8:
	vmovupd	(%rsi), %ymm2			# x[i .. i+3]
	vmovupd	32(%rsi), %ymm4			# x[i+4 .. i+7]
	vmulpd	(%rdx), %ymm2, %ymm2		# * y[i .. i+3]
	vmulpd	32(%rdx), %ymm4, %ymm3		# * y[i+4 .. i+7]
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	add	$64, %rsi
	add	$64, %rdx
	dec	%rdi
	jnz	.Lloop8

.Lremain:
	cmp	$4, %r8
	jb	.Lscalar

	vmovupd	(%rsi), %ymm2
	vmulpd	(%rdx), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	add	$32, %rsi
	add	$32, %rdx
	sub	$4, %r8

.Lscalar:
	test	%r8, %r8
	jz	.Lreduce
.Lsloop:
	vmovsd	(%rsi), %xmm2
	vmulsd	(%rdx), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm5, %xmm5
	add	$8, %rsi
	add	$8, %rdx
	dec	%r8
	jnz	.Lsloop

.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0		# lane-wise combine
	vextractf128 $1, %ymm0, %xmm1		# high half -> xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		# [t0+t2, t1+t3]
	vaddsd	%xmm5, %xmm0, %xmm0		# add scalar tail
	vpermilpd $1, %xmm0, %xmm1		# swap the two halves
	vaddsd	%xmm1, %xmm0, %xmm0		# final sum in low 64 bits

	vzeroupper
	ret

	.cfi_endproc
	.size	dot, .-dot

	.section .note.GNU-stack,"",@progbits
