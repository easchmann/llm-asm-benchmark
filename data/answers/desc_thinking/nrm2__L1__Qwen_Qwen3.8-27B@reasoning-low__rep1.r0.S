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

	vzeroaps	%ymm0       # accumulator 0
	vzeroaps	%ymm1       # accumulator 1

.Lloop:
	vloadupd	%ymm2, (%r8)
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm0, %ymm2

	vloadupd	%ymm2, 32(%r8)
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm1, %ymm2

	add	$64, %r8
	dec	%rdi
	jnz	.Lloop

	# Merge two accumulators
	vaddpd	%ymm0, %ymm0, %ymm1

	# Tail: process remaining 0-7 elements scalar
	xorps	%xmm1, %xmm1

.Ltail:
	test	%rcx, %rcx
	jz	.Lhsum
	vmovsd	%xmm2, (%r8)
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm1, %xmm2
	add	$8, %r8
	dec	%rcx
	jmp	.Ltail

.Lhsum:
	# Horizontal sum of ymm0: [a,b,c,d] -> a+b+c+d
	movdqa	%xmm2, %xmm0              # xmm2 = [a, b]
	vextractf128 %xmm3, %ymm0, $1     # xmm3 = [c, d]
	vaddpd	%xmm2, %xmm2, %xmm3       # xmm2 = [a+c, b+d]
	vshufpd	%xmm3, %xmm2, $1         # xmm3 = [b+d, b+d]
	vaddsd	%xmm2, %xmm2, %xmm3       # xmm2 = [a+b+c+d]
	vaddsd	%xmm2, %xmm2, %xmm1       # add tail sum
	vsqrtsd	%xmm0, %xmm2, %xmm2     # sqrt

	ret

.Lzero:
	vpxor	%xmm0, %xmm0
	ret

	.size nrm2, .-nrm2
