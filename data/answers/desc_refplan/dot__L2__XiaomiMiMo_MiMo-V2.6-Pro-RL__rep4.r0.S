/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: n -> rdi, x -> rsi, y -> rdx, result -> xmm0
 *
 * Computes sum_{i=0}^{n-1} x[i] * y[i].
 *
 * Uses AVX (256-bit, 4 doubles per vector) for the bulk of the work and a
 * scalar loop for the trailing n % 4 elements. Only caller-saved registers
 * are touched, so nothing needs to be preserved on the stack.
 */

	.text
	.globl	dot
	.type	dot, @function
dot:
	vxorpd	%ymm0, %ymm0, %ymm0		# 4-lane accumulator = 0.0

	xorl	%ecx, %ecx			# i = 0
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & ~3 (vector limit)

	.p2align 4
.Lvloop:
	cmpq	%rax, %rcx
	jge	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1		# x[i .. i+3]
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# * y[i .. i+3]
	vaddpd	%ymm1, %ymm0, %ymm0		# accumulate
	addq	$4, %rcx
	jmp	.Lvloop

.Lreduce:
	# Horizontally sum the four lanes of ymm0 into the low lane.
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = lanes 2,3
	vaddpd	%xmm1, %xmm0, %xmm0		# [s0+s2, s1+s3]
	vpermilpd	$1, %xmm0, %xmm1	# [s1+s3, s0+s2]
	vaddsd	%xmm1, %xmm0, %xmm0		# s0+s1+s2+s3
	# (xmm0 upper lanes are zeroed by the 128-bit VEX instructions; the
	#  sum itself is complete in bits [63:0].)

	.p2align 4
.Lsloop:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lsloop

.Ldone:
	vzeroupper
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
