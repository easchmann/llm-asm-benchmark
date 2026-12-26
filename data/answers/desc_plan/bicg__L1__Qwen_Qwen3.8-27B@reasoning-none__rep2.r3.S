	.section .text
	.globl bicg
	.type bicg, @function

bicg:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save arguments
	movq %rdi, %rbx          # rbx = m
	movq %rsi, %r12          # r12 = n
	movq %rdx, %r13          # r13 = A
	movq %rcx, %r14          # r14 = s
	movq %r8,  %r15          # r15 = q
	movq %r9,  %r11          # r11 = p
	movq 8(%rsp), %r10       # r10 = r (stack arg)

	vxorpd %ymm0, %ymm0, %ymm0

	# Zero out s (m elements)
	# Use a simple scalar loop since we need to handle arbitrary m
	movq %rbx, %r11          # r11 = m (count)
	xorq %rax, %rax          # rax = offset index
	movq %r14, %rcx          # rcx = s pointer

	.zeroloop:
	testq %r11, %r11
	je   .zerodone
	movq $0, (%rcx, %rax, 1)
	addq $8, %rax
	decq %r11
	jmp  .zeroloop

	.zerodone:
	xorq %rdi, %rdi          # i = 0 (outer loop counter)

	# Outer loop: for each row i
	.oextest:
	cmpq %r12, %rdi
	jge  .ofinish

	.oloop:
	# Load r[i] and broadcast to ymm
	vbroadcastsd (%r10, %rdi, 8), %ymm1

	# Compute A[i] pointer: A + i*m*8
	movq %rdi, %rax
	imulq %rbx, %rax
	shlq $3, %rax
	addq %r13, %rax          # rax = &A[i][0]

	# Initialize accumulator for q[i] to 0
	vxorpd %ymm0, %ymm0, %ymm0

	# Pointers for inner loop
	movq %rax, %rsi          # rsi = A[i] pointer
	movq %r11, %rdx          # rdx = p pointer
	movq %r14, %rcx          # rcx = s pointer
	movq %rbx, %r11          # r11 = m (count)

	# Vectorized inner loop (4 doubles at a time)
	shrq $2, %r11            # r11 = m / 4

	.vloop:
	testq %r11, %r11
	je   .vrem
	vmovupd (%rsi), %ymm2
	vmovupd (%rdx), %ymm3
	vmovupd (%rcx), %ymm4
	# acc += A * p
	vfmadd231pd %ymm3, %ymm2, %ymm0
	# s += r_i * A
	vmulpd %ymm1, %ymm2, %ymm5
	vaddpd %ymm5, %ymm4, %ymm4
	vmovupd %ymm4, (%rcx)
	addq $32, %rsi
	addq $32, %rdx
	addq $32, %rcx
	decq %r11
	jmp  .vloop

	.vrem:
	# Handle remaining 0-3 elements scalar
	movq %rbx, %r11
	andq $3, %r11

	.sloop:
	testq %r11, %r11
	je   .sdone
	vmovsd (%rsi), %xmm2
	vmovsd (%rdx), %xmm3
	vmovsd (%rcx), %xmm4
	# acc += A * p
	vmulsd %xmm3, %xmm2, %xmm5
	vaddsd %xmm5, %xmm0, %xmm0
	# s += r_i * A
	vmulsd %xmm1, %xmm2, %xmm5
	vaddsd %xmm5, %xmm4, %xmm4
	vmovsd %xmm4, (%rcx)
	addq $8, %rsi
	addq $8, %rdx
	addq $8, %rcx
	decq %r11
	jmp  .sloop

	.sdone:
	# Reduce ymm0 to scalar and store q[i]
	vunpcklpd %ymm0, %ymm0, %ymm2
	vunpckhpd %ymm0, %ymm0, %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	vextractf128 $1, %ymm2, %xmm3
	vaddsd %xmm3, %xmm2, %xmm2
	vmovsd %xmm2, (%r15, %rdi, 8)

	incq %rdi
	cmpq %r12, %rdi
	jl   .oloop

	.ofinish:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size bicg, .-bicg
	.section .note.GNU-stack, "", @progbits
