	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Arguments:
	# %rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# %rdx = A
	# %rcx = B
	# %r8   = tmp (unused)
	# %r9   = x
	# 8(%rsp) = y

	# Save callee-saved registers
	pushq  %rbx
	pushq  %rbp
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15
	pushq  %r10
	pushq  %r11

	# Setup pointers
	movq   %rdi, %r12          # r12 = n
	movq   %rdx, %r13          # r13 = A base
	movq   %rcx, %r14          # r14 = B base
	movq   %r9,  %r15          # r15 = x base
	movq   8(%rsp), %r10       # r10 = y base

	# Loop counter
	xorq   %rbx, %rbx          # rbx = i = 0

.Louter_loop:
	# Check if i < n
	cmpq   %r12, %rbx
	jge    .Lend

	# Initialize accumulators for A and B
	vxorpd %ymm0, %ymm0, %ymm0
	vxorpd %ymm1, %ymm1, %ymm1
	vxorpd %ymm2, %ymm2, %ymm2
	vxorpd %ymm3, %ymm3, %ymm3
	vxorpd %ymm4, %ymm4, %ymm4
	vxorpd %ymm5, %ymm5, %ymm5
	vxorpd %ymm6, %ymm6, %ymm6
	vxorpd %ymm7, %ymm7, %ymm7

	# Pointers for inner loop
	movq   %r13, %rax          # rax = current A row pointer
	movq   %r14, %rsi          # rsi = current B row pointer
	movq   %r15, %rdx          # rdx = current x pointer
	movq   %r10, %r11          # r11 = current y pointer

	# Compute number of 16-element blocks
	movq   %r12, %rcx
	shr    $4, %rcx            # rcx = n / 16

.Linner_loop:
	# Check if rcx > 0
	cmpq   $0, %rcx
	je     .Lscalar_loop

	# Load A
	vmovupd 0(%rax), %ymm8
	vmovupd 32(%rax), %ymm9
	vmovupd 64(%rax), %ymm10
	vmovupd 96(%rax), %ymm11

	# Load X
	vmovupd 0(%rdx), %ymm12
	vmovupd 32(%rdx), %ymm13
	vmovupd 64(%rdx), %ymm14
	vmovupd 96(%rdx), %ymm15

	# FMA for A
	vfmadd213pd %ymm8, %ymm12, %ymm0   # ymm0 += ymm8 * ymm12
	vfmadd213pd %ymm9, %ymm13, %ymm1   # ymm1 += ymm9 * ymm13
	vfmadd213pd %ymm10, %ymm14, %ymm2  # ymm2 += ymm10 * ymm14
	vfmadd213pd %ymm11, %ymm15, %ymm3  # ymm3 += ymm11 * ymm15

	# Load B
	vmovupd 0(%rsi), %ymm8
	vmovupd 32(%rsi), %ymm9
	vmovupd 64(%rsi), %ymm10
	vmovupd 96(%rsi), %ymm11

	# Load X again
	vmovupd 0(%rdx), %ymm12
	vmovupd 32(%rdx), %ymm13
	vmovupd 64(%rdx), %ymm14
	vmovupd 96(%rdx), %ymm15

	# FMA for B
	vfmadd213pd %ymm8, %ymm12, %ymm4   # ymm4 += ymm8 * ymm12
	vfmadd213pd %ymm9, %ymm13, %ymm5   # ymm5 += ymm9 * ymm13
	vfmadd213pd %ymm10, %ymm14, %ymm6  # ymm6 += ymm10 * ymm14
	vfmadd213pd %ymm11, %ymm15, %ymm7  # ymm7 += ymm11 * ymm15

	# Advance pointers
	addq   $128, %rax
	addq   $128, %rsi
	addq   $128, %rdx
	decq   %rcx
	jmp    .Linner_loop

.Lscalar_loop:
	# Handle remainder (n % 16 elements)
	movq   %r12, %rcx
	andq   $15, %rcx            # rcx = n % 16

.Lscalar_body:
	# Check if rcx > 0
	cmpq   $0, %rcx
	je     .Lreduce

	# Load A, B, X
	vmovsd 0(%rax), %xmm8
	vmovsd 0(%rsi), %xmm9
	vmovsd 0(%rdx), %xmm10

	# Multiply
	vmulsd %xmm10, %xmm8, %xmm11  # xmm11 = A * X
	vmulsd %xmm10, %xmm9, %xmm12  # xmm12 = B * X

	# Add to ymm0[0] and ymm4[0]
	vextractf128 %xmm13, %ymm0, 0
	vaddsd %xmm11, %xmm13, %xmm13
	vinsertf128 %xmm13, %ymm0, 0

	vextractf128 %xmm13, %ymm4, 0
	vaddsd %xmm12, %xmm13, %xmm13
	vinsertf128 %xmm13, %ymm4, 0

	addq   $8, %rax
	addq   $8, %rsi
	addq   $8, %rdx
	decq   %rcx
	jmp    .Lscalar_body

.Lreduce:
	# Reduce A accumulators (ymm0-3) to a scalar
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	vaddpd %ymm3, %ymm0, %ymm0
	vextractf128 %xmm13, %ymm0, 0
	vextractf128 %xmm14, %ymm0, 1
	vaddpd %xmm14, %xmm13, %xmm13
	vextractf128 %xmm14, %xmm13, 0
	vshufpd $1, %xmm14, %xmm14, %xmm14
	vaddsd %xmm14, %xmm13, %xmm13  # xmm13[0] = sum_A

	# Reduce B accumulators (ymm4-7) to a scalar
	vaddpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm6, %ymm4, %ymm4
	vaddpd %ymm7, %ymm4, %ymm4
	vextractf128 %xmm14, %ymm4, 0
	vextractf128 %xmm15, %ymm4, 1
	vaddpd %xmm15, %xmm14, %xmm14
	vextractf128 %xmm15, %xmm14, 0
	vshufpd $1, %xmm15, %xmm15, %xmm15
	vaddsd %xmm15, %xmm14, %xmm14  # xmm14[0] = sum_B

	# Compute y[i] = alpha * sum_A + beta * sum_B
	# alpha is in xmm0, beta is in xmm1
	vmulsd %xmm13, %xmm0, %xmm15  # xmm15 = alpha * sum_A
	vmulsd %xmm14, %xmm1, %xmm13  # xmm13 = beta * sum_B
	vaddsd %xmm13, %xmm15, %xmm15  # xmm15 = alpha * sum_A + beta * sum_B

	# Store to y
	movsd  %xmm15, 0(%r11)

	# Advance pointers for next row
	addq   %r12, %r13          # r13 += n (next A row)
	addq   %r12, %r14          # r14 += n (next B row)
	addq   $8, %r10            # r10 += 8 (next y element)
	incq   %rbx
	jmp    .Louter_loop

.Lend:
	vzeroupper
	popq   %r11
	popq   %r10
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbp
	popq   %rbx
	ret

	.size gesummv, .-gesummv
