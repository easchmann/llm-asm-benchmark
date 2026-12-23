	.globl dot
	.type dot, @function

dot:
	# rdi = n, rsi = x, rdx = y
	# Returns result in xmm0

	# Compute number of full 8-element groups
	mov     rax, rdi
	shr     rax, 3              # rax = n / 8

	# Set up pointers
	mov     r8, rsi             # r8 = x
	mov     r9, rdx             # r9 = y

	# Zero 256-bit accumulators
	vpxor   ymm0, ymm0, ymm0
	vpxor   ymm1, ymm1, ymm1

	# Main loop: process 8 doubles per iteration
.Lmain:
	vmovupd ymm2, 0(r8)
	vmovupd ymm3, 0(r9)
	vmulpd  ymm2, ymm2, ymm3
	vaddpd  ymm0, ymm0, ymm2

	vmovupd ymm2, 32(r8)
	vmovupd ymm3, 32(r9)
	vmulpd  ymm2, ymm2, ymm3
	vaddpd  ymm1, ymm1, ymm2

	add     r8, 64
	add     r9, 64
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
	vmulsd  xmm1, 0(r8)
	vmulsd  xmm1, xmm1, 0(r9)
	vaddsd  xmm0, xmm0, xmm1
	add     r8, 8
	add     r9, 8
	dec     rax
	jnz     .Lrem

	ret
	.size dot, .-dot
