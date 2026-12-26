.code64
.globl dot
.type dot, @function

dot:
	# rdi = n, rsi = x, rdx = y
	# Returns result in xmm0

	# Compute number of full 8-element groups
	mov     rax, rdi
	shr     rax, 3              # rax = n / 8

	# Zero 256-bit accumulators
	vpxor   ymm0, ymm0, ymm0
	vpxor   ymm1, ymm1, ymm1

	# Main loop: process 8 doubles per iteration
.Lmain:
	vmovupd ymm2, 0(rsi)
	vmovupd ymm3, 0(rdx)
	vmulpd  ymm2, ymm2, ymm3
	vaddpd  ymm0, ymm0, ymm2

	vmovupd ymm2, 32(rsi)
	vmovupd ymm3, 32(rdx)
	vmulpd  ymm2, ymm2, ymm3
	vaddpd  ymm1, ymm1, ymm2

	add     rsi, 64
	add     rdx, 64
	dec     rax
	jnz     .Lmain

	# Reduce ymm0 and ymm1 to a single scalar in xmm0
	vaddpd  ymm0, ymm0, ymm1

	# Horizontal sum of 4 doubles in ymm0
	vextractf128 xmm1, ymm0, 1      # xmm1 = upper 128 bits [c, d]
	vaddpd  xmm0, xmm0, xmm1        # xmm0 = [a+c, b+d]
	movhlps xmm1, xmm0              # xmm1 low = b+d
	vaddsd  xmm0, xmm0, xmm1        # xmm0 low = (a+c)+(b+d)

	# Remainder: process n % 8 elements scalar
	mov     rax, rdi
	and     rax, 7

.Lrem:
	vmulsd  xmm1, 0(rsi)
	vmulsd  xmm1, xmm1, 0(rdx)
	vaddsd  xmm0, xmm0, xmm1
	add     rsi, 8
	add     rdx, 8
	dec     rax
	jnz     .Lrem

	ret
	.size dot, .-dot
