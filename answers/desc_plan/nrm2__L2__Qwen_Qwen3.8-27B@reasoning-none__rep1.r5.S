	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# Arguments: rdi = n, rsi = x
	# Return value in xmm0

	# Save n in rcx, use rdi as index (element index)
	mov	%rdi, %rcx
	xor	%rdi, %rdi

	# Zero accumulator
	vxorpd %ymm2, %ymm2, %ymm2

	# Vector loop: process 4 doubles at a time
.Lvec_loop:
	# Check if we have at least 4 elements left
	# We need rdi + 4 <= rcx
	lea	(%rdi, 4), %r8
	cmp	%rcx, %r8
	ja	.Lscalar_start

.Lvec_body:
	vmovupd (%rsi, %rdi, 8), %ymm0
	vmulpd %ymm0, %ymm0, %ymm1
	vaddpd %ymm1, %ymm2, %ymm2
	add	$4, %rdi
	jmp	.Lvec_loop

.Lscalar_start:
	# Reduce ymm2 to a scalar in xmm0
	vextractf128 $0, %ymm2, %xmm0
	vextractf128 $1, %ymm2, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0
	# Horizontal add
	vpermilpd $0x1, %xmm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0

	# Scalar loop for remaining elements
.Lscalar_loop:
	cmp	%rcx, %rdi
	jge	.Ldone_scalar
	movsd	(%rsi, %rdi, 8), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm0
	incq	%rdi
	jmp	.Lscalar_loop

.Ldone_scalar:
	sqrtsd	%xmm0, %xmm0
	ret

	.size nrm2, .-nrm2
