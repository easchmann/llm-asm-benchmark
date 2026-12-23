	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# rdi = n, rsi = x
	# Return in xmm0

	test	%rdi, %rdi
	jbe	.Lzero

	mov	%rsi, %r8        # r8 = current pointer
	mov	%rdi, %rcx
	and	$7, %rcx         # rcx = n % 8 (tail count)
	shr	$3, %rdi         # rdi = n / 8 (main loop count)

	vpxor	%ymm0, %ymm0, %ymm0
	vpxor	%ymm1, %ymm1, %ymm1

.Lloop:
	vmovupd	%ymm2, (%r8)
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	vmovupd	%ymm2, 32(%r8)
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm2, %ymm1

	add	$64, %r8
	dec	%rdi
	jnz	.Lloop

	# Merge two accumulators: ymm0 = [a, b, c, d]
	vaddpd	%ymm0, %ymm1, %ymm0

	# Horizontal sum
	vextractf128 $1, %ymm0, %xmm2       # xmm2 = [c, d]
	vmovdqa	%xmm0, %xmm3               # xmm3 = [a, b]
	vaddpd	%xmm3, %xmm2, %xmm3         # xmm3 = [a+c, b+d]
	vshufpd	$0x5, %xmm3, %xmm3, %xmm2  # xmm2 = [b+d, b+d]
	vaddsd	%xmm3, %xmm2, %xmm3         # xmm3[0] = a+b+c+d

	vzeroupper

	# Tail: process remaining elements
	vpxor	%xmm2, %xmm2, %xmm2

.Ltail:
	test	%rcx, %rcx
	jz	.Ldone
	vmovsd	(%r8), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm2, %xmm4, %xmm2
	add	$8, %r8
	dec	%rcx
	jmp	.Ltail

.Ldone:
	vaddsd	%xmm3, %xmm2, %xmm3
	vsqrtsd	%xmm3, %xmm3, %xmm3
	vmovsd	%xmm3, %xmm0
	ret

.Lzero:
	vpxor	%xmm0, %xmm0, %xmm0
	ret

	.size nrm2, .-nrm2
