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

	# Initialize accumulator to 0.0
	xorpd %xmm0, %xmm0

	# Handle case n < 4: use scalar loop
	cmp $4, %rdi
	jl .L_scalar_loop

	# AVX2 loop: process 4 doubles per iteration
	vxorpd %ymm0, %ymm0, %ymm0
	mov %rdi, %rcx
	shr $2, %rcx            # rcx = n / 4 (number of full iterations)
	xor %rax, %rax          # element counter

.L_avx2_loop:
	# Load 4 doubles from x and y
	vmovupd (%rsi, %rax, 8), %ymm1
	vmovupd (%rdx, %rax, 8), %ymm2
	# Multiply and accumulate
	vmulpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0

	# Move to next 4 elements
	add $4, %rax
	cmp %rcx, %rax
	jl .L_avx2_loop

	# Horizontal sum of ymm0: [a, b, c, d] -> scalar
	vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
	vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [a+c, b+d]
	vshufpd $1, %xmm0, %xmm0, %xmm1 # xmm1 = [b+d, a+c]
	vaddsd %xmm1, %xmm0, %xmm0      # xmm0 = (a+c)+(b+d) in low 64 bits

	# Handle remaining elements (n % 4)
	mov %rdi, %rcx
	and $3, %rcx            # rcx = n % 4
	jz .L_done

	# rax already points to first remaining element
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
	# Scalar loop for n < 4
	xor %rax, %rax

.L_scalar_loop_body:
	movsd (%rsi, %rax, 8), %xmm1
	movsd (%rdx, %rax, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	inc %rax
	cmp %rdi, %rax
	jl .L_scalar_loop_body

.L_done:
	vzeroupper           # Clear upper bits of YMM registers
	ret
