	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# Arguments: rdi = n, rsi = x
	# Return value in xmm0

	# Save n in rcx, use rdi as index (element index)
	mov     rcx, rdi
	xor     rdi, rdi

	# Zero accumulator
	vxorpd  ymm2, ymm2, ymm2

	# Vector loop: process 4 doubles at a time
.Lvec_loop:
	cmp     rdi, rcx
	jge     .Lscalar_start

	# Check if we have at least 4 elements left
	cmp     rdi, rcx
	jge     .Lscalar_start

	# We need rdi + 4 <= rcx
	lea     r8, [rdi + 4]
	cmp     r8, rcx
	ja      .Lscalar_start

.Lvec_body:
	vmovupd ymm0, [rsi + rdi*8]
	vmulpd  ymm1, ymm0, ymm0
	vaddpd  ymm2, ymm2, ymm1
	add     rdi, 4
	jmp     .Lvec_loop

.Lscalar_start:
	# Reduce ymm2 to a scalar in xmm0
	vextractf128 xmm0, ymm2, 0
	vextractf128 xmm1, ymm2, 1
	vaddpd   xmm0, xmm0, xmm1
	# Horizontal add
	vpermilpd xmm1, xmm0, 0x1
	vaddpd   xmm0, xmm0, xmm1

	# Scalar loop for remaining elements
.Lscalar_loop:
	cmp     rdi, rcx
	jge     .Ldone_scalar
	movsd   xmm3, [rsi + rdi*8]
	mulsd   xmm3, xmm3
	addsd   xmm0, xmm0, xmm3
	inc     rdi
	jmp     .Lscalar_loop

.Ldone_scalar:
	sqrtsd  xmm0, xmm0
	ret

	.size nrm2, .-nrm2
