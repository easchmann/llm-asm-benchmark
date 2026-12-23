	.text
	.globl dot
	.type dot, @function

dot:
	# Arguments:
	#   %rdi = n
	#   %rsi = x
	#   %rdx = y

	# Zero out scalar accumulator
	xorpd %xmm0, %xmm0

	# Zero out vector accumulator (entire YMM register)
	vxorpd %ymm1, %ymm1, %ymm1

	# Save original n in %rax
	movq %rdi, %rax

	# Compute n_remain = n % 4
	movq %rax, %rcx
	andq $3, %rcx

	# Compute n_vec = n / 4
	shrq $2, %rax

	# Vector main loop: process 4 doubles at a time
	cmpq $0, %rax
	je .Ltail

.Lvec_loop:
	vmovupd (%rsi), %ymm2
	vmovupd (%rdx), %ymm3

	vmulpd %ymm3, %ymm2, %ymm2
	vaddpd %ymm2, %ymm1, %ymm1

	addq $32, %rsi
	addq $32, %rdx

	decq %rax
	jnz .Lvec_loop

	# Reduce 4 doubles in ymm1 to a single scalar sum
	# ymm1 = [d0, d1, d2, d3]
	# Lower 128 bits (xmm1): [d0, d1]
	# Extract upper 128 bits to xmm2 (using xmm2 as destination)
	vextractf128 $1, %ymm1, %xmm2
	# xmm2: [d2, d3]

	# Add pairwise: xmm1 = [d0+d2, d1+d3]
	vaddpd %xmm2, %xmm1, %xmm1

	# Add the two halves: xmm2 = high 64 bits of xmm1
	movlhps %xmm1, %xmm2
	addsd %xmm2, %xmm1

	# Add vector sum to scalar accumulator
	addsd %xmm1, %xmm0

.Ltail:
	# Scalar tail loop: process remaining %rcx elements (0 to 3)
	cmpq $0, %rcx
	je .Lend

.Ltail_loop:
	movsd (%rsi), %xmm2
	movsd (%rdx), %xmm3

	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm0

	addq $8, %rsi
	addq $8, %rdx

	decq %rcx
	jnz .Ltail_loop

.Lend:
	vzeroupper
	ret

	.size dot, .-dot
