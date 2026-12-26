	.text
	.globl gemm
	.type gemm, @function

gemm:
	# Save callee-saved registers we will use
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# System V AMD64 ABI:
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rcx = C
	# %r8 = A
	# %r9 = B

	# Move args to callee-saved registers
	movq %rdi, %rbx      # rbx = ni
	movq %rsi, %r12      # r12 = nj
	movq %rdx, %r13      # r13 = nk
	movq %rcx, %r14      # r14 = C base
	movq %r8, %r15       # r15 = A base
	movq %r9, %rbp       # rbp = B base

	# Save alpha and beta in XMM registers
	movapd %xmm0, %xmm5  # xmm5 = alpha
	movapd %xmm1, %xmm6  # xmm6 = beta

	# Broadcast alpha and beta to YMM
	vbroadcastsd %xmm5, %ymm4  # ymm4 = alpha
	vbroadcastsd %xmm6, %ymm7  # ymm7 = beta

	# Calculate strides
	movq %r13, %rax
	shlq $3, %rax           # rax = nk * 8 = stride_A
	movq %rax, %rsi         # rsi = stride_A

	movq %r12, %rax
	shlq $3, %rax           # rax = nj * 8 = stride_B = stride_C
	movq %rax, %rdi         # rdi = stride_B = stride_C

	# i = 0
	movq $0, %r10

.L_loop_i:
	cmpq %rbx, %r10
	jge .L_end_i

	# Calculate A row base: A + i * stride_A
	movq %r10, %rax
	imulq %rsi, %rax, %rax
	addq %r15, %rax
	movq %rax, %rdx         # rdx = A row pointer

	# Calculate C row base: C + i * stride_C
	movq %r10, %rax
	imulq %rdi, %rax, %rax
	addq %r14, %rax
	movq %rax, %r8          # r8 = C row pointer

	# j = 0
	movq $0, %r11

.L_loop_j:
	cmpq %r12, %r11
	jge .L_next_i

	# remaining = nj - j
	movq %r12, %rax
	subq %r11, %rax
	cmpq $4, %rax
	jl .L_scalar_j

	# --- Vector path: process 4 elements at a time ---

	# Load C[i][j..j+3] into ymm1
	lea (%r8, %r11, 8), %rax
	vmovups (%rax), %ymm1

	# Zero accumulator
	vxorpd %ymm0, %ymm0, %ymm0

	# k = 0
	movq $0, %r9

.L_vec_k:
	cmpq %r13, %r9
	jge .L_vec_k_end

	# Load A[i][k] and broadcast
	movsd (%rdx, %r9, 8), %xmm2
	vbroadcastsd %xmm2, %ymm2

	# Load B[k][j..j+3]
	# Address: B + k * stride_B + j * 8
	movq %r9, %rax
	imulq %rdi, %rax, %rax
	lea (%rbp, %r11, 8), %rax
	vmovups (%rax), %ymm3

	# Accumulate: ymm0 += ymm2 * ymm3
	vmulpd %ymm3, %ymm2, %ymm2
	vaddpd %ymm2, %ymm0, %ymm0

	incq %r9
	jmp .L_vec_k

.L_vec_k_end:
	# ymm0 = sum(A*B)
	# ymm1 = C_old
	# result = ymm0 * alpha + ymm1 * beta

	vmulpd %ymm4, %ymm0, %ymm0  # ymm0 *= alpha
	vmulpd %ymm7, %ymm1, %ymm1  # ymm1 *= beta
	vaddpd %ymm1, %ymm0, %ymm0  # ymm0 += ymm1

	# Store to C[i][j..j+3]
	lea (%r8, %r11, 8), %rax
	vmovups %ymm0, (%rax)

	# j += 4
	addq $4, %r11
	jmp .L_loop_j

.L_scalar_j:
	# --- Scalar path: process one element at a time ---

	# Load C[i][j] into xmm1
	movsd (%r8, %r11, 8), %xmm1

	# Zero accumulator
	vxorpd %xmm0, %xmm0, %xmm0

	# k = 0
	movq $0, %r9

.L_scalar_k:
	cmpq %r13, %r9
	jge .L_scalar_k_end

	# Load A[i][k]
	movsd (%rdx, %r9, 8), %xmm2

	# Load B[k][j]
	# Address: B + k * stride_B + j * 8
	movq %r9, %rax
	imulq %rdi, %rax, %rax
	lea (%rbp, %r11, 8), %rax
	movsd (%rax), %xmm3

	# Accumulate: xmm0 += xmm2 * xmm3
	vmulsd %xmm3, %xmm2, %xmm2
	vaddsd %xmm2, %xmm0, %xmm0

	incq %r9
	jmp .L_scalar_k

.L_scalar_k_end:
	# xmm0 = sum(A*B)
	# xmm1 = C_old
	# result = xmm0 * alpha + xmm1 * beta

	vmulsd %xmm5, %xmm0, %xmm0  # xmm0 *= alpha
	vmulsd %xmm6, %xmm1, %xmm1  # xmm1 *= beta
	vaddsd %xmm1, %xmm0, %xmm0  # xmm0 += xmm1

	# Store to C[i][j]
	lea (%r8, %r11, 8), %rax
	movsd %xmm0, (%rax)

	# j += 1
	incq %r11
	jmp .L_loop_j

.L_next_i:
	# i += 1
	incq %r10
	jmp .L_loop_i

.L_end_i:
	# Pop and return
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
