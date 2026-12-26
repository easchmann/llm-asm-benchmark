	.text
	.globl jacobi1d
	.type jacobi1d, @function

	# Align the constant for AVX loads
	.align 32
	.type one_third, @object
	.size one_third, 32
one_third:
	.double 0.333333333333333314829616256247, 0.333333333333333314829616256247
	.double 0.333333333333333314829616256247, 0.333333333333333314829616256247
	.double 0.333333333333333314829616256247, 0.333333333333333314829616256247
	.double 0.333333333333333314829616256247, 0.333333333333333314829616256247

	# Scalar version of 1/3.0 for scalar loop
	.type one_third_scalar, @object
	.size one_third_scalar, 8
one_third_scalar:
	.double 0.333333333333333314829616256247

jacobi1d:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Early exit if tsteps <= 0 or n < 3
	cmpq $0, %rdi
	jle .done
	cmpq $3, %rsi
	jl .done

	# Save arguments to callee-saved registers
	movq %rdi, %r14   # r14 = tsteps counter
	movq %rsi, %r13   # r13 = n
	movq %rdx, %r15   # r15 = A
	movq %rcx, %r12   # r12 = B

	# Load constant 1/3.0 into ymm5
	vmovupd one_third(%rip), %ymm5

	# Calculate M = n - 2
	subq $2, %r13      # r13 = M = n - 2

	# Pre-compute V_max and rem for M
	movq %r13, %r9    # r9 = M
	movq %r13, %r11   # r11 = M
	shrq $3, %r11     # r11 = V_max = M / 8
	andq $7, %r9      # r9 = rem = M % 8

.outer_loop:
	# Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)
	# Source: A, Destination: B
	leaq 8(%r15), %rbx   # rbx = A + 8 (pointing to A[1])
	leaq 8(%r12), %r10   # r10 = B + 8 (pointing to B[1])

	# Vector Loop Phase 1
	movq %r11, %r8       # r8 = V_max (loop counter)
	cmpq $0, %r8
	jle .scalar_phase1

.vec_loop_phase1:
	vmovupd (%rbx), %ymm0      # A[i] .. A[i+7]
	vmovupd -8(%rbx), %ymm1    # A[i-1] .. A[i+6]
	vmovupd 8(%rbx), %ymm2     # A[i+1] .. A[i+8]
	vaddpd %ymm1, %ymm0, %ymm3
	vaddpd %ymm2, %ymm3, %ymm3
	vmulpd %ymm5, %ymm3, %ymm4
	vmovupd %ymm4, (%r10)
	addq $64, %rbx
	addq $64, %r10
	decq %r8
	jnz .vec_loop_phase1

.scalar_phase1:
	movq %r9, %r8        # r8 = rem (loop counter)
	cmpq $0, %r8
	jle .phase2_setup

.scalar_loop_phase1:
	movsd -8(%rbx), %xmm0
	movsd (%rbx), %xmm1
	movsd 8(%rbx), %xmm2
	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0
	mulsd one_third_scalar(%rip), %xmm0
	movsd %xmm0, (%r10)
	addq $8, %rbx
	addq $8, %r10
	decq %r8
	jnz .scalar_loop_phase1

.phase2_setup:
	# Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3)
	# Source: B, Destination: A
	leaq 8(%r12), %rbx   # rbx = B + 8 (pointing to B[1], source)
	leaq 8(%r15), %r10   # r10 = A + 8 (pointing to A[1], destination)

	# Vector Loop Phase 2
	movq %r11, %r8       # r8 = V_max
	cmpq $0, %r8
	jle .scalar_phase2

.vec_loop_phase2:
	vmovupd (%rbx), %ymm0      # B[i] .. B[i+7]
	vmovupd -8(%rbx), %ymm1    # B[i-1] .. B[i+6]
	vmovupd 8(%rbx), %ymm2     # B[i+1] .. B[i+8]
	vaddpd %ymm1, %ymm0, %ymm3
	vaddpd %ymm2, %ymm3, %ymm3
	vmulpd %ymm5, %ymm3, %ymm4
	vmovupd %ymm4, (%r10)
	addq $64, %rbx
	addq $64, %r10
	decq %r8
	jnz .vec_loop_phase2

.scalar_phase2:
	movq %r9, %r8        # r8 = rem
	cmpq $0, %r8
	jle .outer_next

.scalar_loop_phase2:
	movsd -8(%rbx), %xmm0
	movsd (%rbx), %xmm1
	movsd 8(%rbx), %xmm2
	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0
	mulsd one_third_scalar(%rip), %xmm0
	movsd %xmm0, (%r10)
	addq $8, %rbx
	addq $8, %r10
	decq %r8
	jnz .scalar_loop_phase2

.outer_next:
	decq %r14
	jnz .outer_loop

.done:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size jacobi1d, .-jacobi1d
