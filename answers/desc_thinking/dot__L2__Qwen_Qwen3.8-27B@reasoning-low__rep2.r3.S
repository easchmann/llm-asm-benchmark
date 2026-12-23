.code64
.globl dot
.type dot, @function

dot:
	# rdi = n, rsi = x, rdx = y
	# Returns result in xmm0

	# Compute number of full 8-element groups
	movq    %rdi, %rax
	shrq    $3, %rax              # rax = n / 8

	# Zero 256-bit accumulators
	vpxorq  %ymm0, %ymm0, %ymm0
	vpxorq  %ymm1, %ymm1, %ymm1

	# Main loop: process 8 doubles per iteration
.Lmain:
	vmovupd (%rsi), %ymm2
	vmovupd (%rdx), %ymm3
	vmulpd  %ymm2, %ymm3, %ymm2
	vaddpd  %ymm0, %ymm2, %ymm0

	vmovupd 32(%rsi), %ymm2
	vmovupd 32(%rdx), %ymm3
	vmulpd  %ymm2, %ymm3, %ymm2
	vaddpd  %ymm1, %ymm2, %ymm1

	addq    $64, %rsi
	addq    $64, %rdx
	decq    %rax
	jnz     .Lmain

	# Reduce ymm0 and ymm1 to a single scalar
	vaddpd  %ymm0, %ymm1, %ymm0

	# Horizontal sum of 4 doubles in ymm0
	vextractf128 $1, %ymm0, %xmm1   # xmm1 = upper 128 bits [c, d]
	vaddpd  %xmm0, %xmm1, %xmm0     # xmm0 = [a+c, b+d]
	movhlps %xmm0, %xmm1            # xmm1 low = b+d
	vaddsd  %xmm0, %xmm1, %xmm0     # xmm0 low = (a+c)+(b+d)

	# Remainder: process n % 8 elements scalar
	movq    %rdi, %rax
	andq    $7, %rax

.Lrem:
	testq   %rax, %rax
	jz      .Ldone
	movsd   (%rsi), %xmm1
	movsd   (%rdx), %xmm2
	vmulsd  %xmm1, %xmm2, %xmm2
	vaddsd  %xmm0, %xmm2, %xmm0
	addq    $8, %rsi
	addq    $8, %rdx
	decq    %rax
	jnz     .Lrem

.Ldone:
	ret
	.size dot, .-dot
