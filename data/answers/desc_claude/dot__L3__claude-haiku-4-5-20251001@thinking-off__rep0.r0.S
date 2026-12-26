	.text
	.globl dot
	.type dot, @function

dot:
	# Arguments (System V calling convention):
	# rdi = n (number of elements)
	# rsi = x (pointer to double array)
	# rdx = y (pointer to double array)
	#
	# Return value in xmm0 (double)

	# Handle edge case: n <= 0
	cmp $0, %rdi
	jle .L_zero

	# Initialize accumulator to 0.0
	xorpd %xmm0, %xmm0

	# Check if we can use AVX2 (process 4 doubles at a time)
	cmp $4, %rdi
	jl .L_scalar_loop

	# AVX2 loop: process 4 doubles per iteration
	# We'll use ymm0 for accumulating 4 products, then reduce at the end
	vxorpd %ymm0, %ymm0, %ymm0
	mov %rdi, %rcx
	shr $2, %rcx            # rcx = n / 4
	xor %rax, %rax          # index counter

.L_avx2_loop:
	# Load 4 doubles from x into ymm1
	vmovupd (%rsi, %rax, 8), %ymm1
	# Load 4 doubles from y into ymm2
	vmovupd (%rdx, %rax, 8), %ymm2
	# Multiply and accumulate
	vmulpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0

	# Move to next 4 elements
	add $4, %rax
	cmp %rcx, %rax
	jl .L_avx2_loop

	# Horizontal sum of ymm0
	# Shuffle and add to reduce to a single double
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0
	vshufpd $1, %xmm0, %xmm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0

	# Handle remaining elements (n % 4)
	mov %rdi, %rcx
	and $3, %rcx            # rcx = n % 4
	jz .L_done

	mov %rdi, %rax
	sub %rcx, %rax          # rax = (n / 4) * 4

.L_scalar_remaining:
	movsd (%rsi, %rax, 8), %xmm1
	movsd (%rdx, %rax, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	inc %rax
	cmp %rdi, %rax
	jl .L_scalar_remaining

	jmp .L_done

.L_scalar_loop:
	# Scalar loop for small n
	xor %rax, %rax
	xorpd %xmm0, %xmm0

.L_scalar_loop_body:
	movsd (%rsi, %rax, 8), %xmm1
	movsd (%rdx, %rax, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	inc %rax
	cmp %rdi, %rax
	jl .L_scalar_loop_body

	jmp .L_done

.L_zero:
	xorpd %xmm0, %xmm0

.L_done:
	# Result is already in xmm0 (or low 64-bits for double)
	vzeroupper           # Clear upper bits of YMM registers
	ret
