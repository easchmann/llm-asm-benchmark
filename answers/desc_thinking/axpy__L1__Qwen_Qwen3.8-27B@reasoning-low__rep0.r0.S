	.global axpy
	.type axpy, @function

axpy:
	# rdi = n, xsd = a, rsi = x, rdx = y

	# Broadcast scalar a into all 4 lanes of ymm0
	vmovsd	xsd, xmm0
	vshufpd	$0, xmm0, xmm1
	vinsertf128 $1, xmm1, xmm1, ymm0

	# Main loop: process 4 doubles (32 bytes) per iteration
	mov	rdi, rcx
	shr	rcx, 2
	jz	.Ltail

	.align 16
.Lloop:
	vmulpd	[rsi], ymm0, ymm1
	vaddpd	[rdx], ymm1, ymm1
	vmovupd	ymm1, [rdx]
	add	$32, rsi
	add	$32, rdx
	dec	rcx
	jnz	.Lloop

	# Tail: handle remaining 0-3 elements scalar
.Ltail:
	mov	rdi, r8
	and	$3, r8
	jz	.Ldone

	vmulsd	[rsi], xmm0, xmm1
	vaddsd	[rdx], xmm1, xmm1
	vmovsd	xmm1, [rdx]
	add	$8, rsi
	add	$8, rdx
	dec	r8
	jz	.Ldone

	vmulsd	[rsi], xmm0, xmm1
	vaddsd	[rdx], xmm1, xmm1
	vmovsd	xmm1, [rdx]
	add	$8, rsi
	add	$8, rdx
	dec	r8
	jz	.Ldone

	vmulsd	[rsi], xmm0, xmm1
	vaddsd	[rdx], xmm1, xmm1
	vmovsd	xmm1, [rdx]

.Ldone:
	ret
