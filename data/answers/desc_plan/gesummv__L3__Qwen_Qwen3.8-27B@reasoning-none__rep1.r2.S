	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Arguments (System V AMD64):
	# %rdi = n, %rsi = alpha, %rdx = beta
	# %rcx = A, %r8 = B, %r9 = tmp (unused)
	# 8(%rsp) = x, 16(%rsp) = y

	# Prologue
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Load alpha, beta into YMM
	vmovq  %rsi, %xmm3
	vbroadcastsd %xmm3, %ymm3
	vmovq  %rdx, %xmm4
	vbroadcastsd %xmm4, %ymm4

	# Set up pointers
	movq %rcx, %r12    # r12 = A base
	movq %r8,  %r13    # r13 = B base
	movq %rdi, %r14    # r14 = n
	movq 8(%rsp), %r15 # r15 = x base
	movq 16(%rsp), %rsi# rsi = y pointer

	# Compute stride = n * 8 bytes
	movq %r14, %rbx
	shlq $3, %rbx

	# Outer loop setup
	xorl %eax, %eax    # rax = i (row index)
	movq %r12, %rcx    # rcx = A row pointer
	movq %r13, %r8     # r8 = B row pointer

.Louter:
	# Zero accumulator
	vxorpd %xmm7, %xmm7, %xmm7

	# Inner loop pointers
	movq %rcx, %r11    # r11 = A current
	movq %r8,  %r10    # r10 = B current
	movq %r15, %rdx    # rdx = x current

	# Compute vector and scalar counts
	movq %r14, %r12
	shrq $3, %r12      # r12 = n/8
	movq %r14, %r13
	andq $7, %r13      # r13 = n%8

	# Inner vector loop
	movq %r12, %rcx
.Linner_vec:
	testq %rcx, %rcx
	jz .Linner_scalar_start

	vmovupd (%rdx), %ymm0
	vmovupd (%r11), %ymm1
	vmovupd (%r10), %ymm2

	vmulpd %ymm3, %ymm1, %ymm5
	vmulpd %ymm4, %ymm2, %ymm6
	vaddpd %ymm5, %ymm6, %ymm5
	vmulpd %ymm5, %ymm0, %ymm5

	# Horizontal reduce of ymm5
	vshufpd $5, %ymm5, %ymm7
	vaddpd %ymm5, %ymm7, %ymm5
	vhaddpd %ymm5, %ymm5, %ymm5
	vextractf128 $1, %ymm5, %xmm1
	vaddpd %xmm5, %xmm1, %xmm5
	vmovsd %xmm5, %xmm7
	vaddsd %xmm7, %xmm7, %xmm7

	addq $64, %rdx
	addq $64, %r11
	addq $64, %r10
	decq %rcx
	jnz .Linner_vec

.Linner_scalar_start:
	# Scalar tail
	movq %r13, %rdx
.Linner_scalar:
	testq %rdx, %rdx
	jz .Linner_done

	vmovsd (%r15), %xmm0
	vmovsd (%r11), %xmm1
	vmovsd (%r10), %xmm2

	vmulsd %xmm3, %xmm1, %xmm1
	vmulsd %xmm4, %xmm2, %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	vmulsd %xmm2, %xmm0, %xmm2
	vaddsd %xmm2, %xmm7, %xmm7

	addq $8, %r15
	addq $8, %r11
	addq $8, %r10
	decq %rdx
	jnz .Linner_scalar

.Linner_done:
	vmovsd %xmm7, (%rsi)
	addq $8, %rsi

	# Advance to next row
	addq %rbx, %rcx
	addq %rbx, %r8

	incq %rax
	cmpq %r14, %rax
	jl .Louter

	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gesummv, .-gesummv
