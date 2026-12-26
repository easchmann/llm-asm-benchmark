	.text
	.globl jacobi1d
	.type jacobi1d, @function

jacobi1d:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Arguments:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A
	# %rcx = B

	# Early exit if tsteps <= 0 or n < 3
	cmpq $0, %rdi
	jle .done
	cmpq $3, %rsi
	jl .done

	# Save n in r14 temporarily, then compute M = n - 2
	movq %rsi, %r14
	leaq -2(%rsi), %r13  # r13 = M = n - 2

	# Save original pointers A and B
	# We'll use rbx and r12 as working pointers, so save originals
	# Actually, we need A and B pointers for resetting. Let's use rcx and rdx? No, they are args.
	# We have r13 = M. We need A_ptr and B_ptr.
	# Let's store A in r15 and B in ... wait, we pushed r15.
	# Let's use:
	# r13 = M (n-2)
	# r14 = tsteps (will be decremented)
	# r15 = A pointer
	# We need B pointer too.
	# We have %rdx (A) and %rcx (B) as args.
	# Let's move them to callee-saved registers.
	movq %rdx, %r15   # r15 = A
	movq %rcx, %r12   # r12 = B (but we pushed r12, so we are safe to use it? No, we pushed r12, so it's saved. We can use it as scratch? No, we need to restore it.
	# Wait, I pushed r12, r13, r14, r15, rbx.
	# So I can use r12, r13, r14, r15, rbx freely as long as I restore them.
	# Let's redefine:
	# r13 = M (n-2)
	# r14 = tsteps counter
	# r15 = A pointer
	# r12 = B pointer
	# rbx = current source pointer (A or B depending on phase)
	# We need a destination pointer. Let's use r10? No, r10 is caller-saved.
	# We can use r11? Caller-saved.
	# We have to use callee-saved or stack.
	# Let's use:
	# r12 = B pointer
	# r13 = M
	# r14 = tsteps
	# r15 = A pointer
	# rbx = src_ptr
	# We need dst_ptr. Let's use rax? Caller-saved.
	# We can save dst_ptr in a register or compute it.
	# Since A and B are fixed, dst is either A+1 or B+1.
	# We can compute dst from src? No, they are different arrays.
	# Let's use r9 or r10? They are caller-saved, so we can use them without saving.
	# Let's use r10 for dst_ptr.

	movq %rsi, %r14   # r14 = tsteps

	# Load constant 1/3.0 into ymm5
	vmovupd one_third(%rip), %ymm5

.outer_loop:
	# Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)
	# Source: A, Destination: B
	# src_ptr = A + 1, dst_ptr = B + 1
	leaq 8(%r15), %rbx   # rbx = A + 8 (index 1)
	leaq 8(%r12), %r10   # r10 = B + 8 (index 1)

	# Compute V_max and rem
	movq %r13, %r11      # r11 = M (temp)
	shrq $3, %r11        # r11 = V_max = M / 8
	movq %r13, %r9       # r9 = M (temp)
	andq $7, %r9         # r9 = rem = M % 8

	cmpq $0, %r11
	jle .scalar_phase1

.vec_loop_phase1:
	vmovupd (%rbx), %ymm0
	vmovupd -8(%rbx), %ymm1
	vmovupd 8(%rbx), %ymm2
	vaddpd %ymm1, %ymm0, %ymm3
	vaddpd %ymm2, %ymm3, %ymm3
	vmulpd %ymm5, %ymm3, %ymm4
	vmovupd %ymm4, (%r10)
	addq $64, %rbx
	addq $64, %r10
	decq %r11
	jnz .vec_loop_phase1

.scalar_phase1:
	cmpq $0, %r9
	jle .phase2_setup

.scalar_loop_phase1:
	movsd -8(%rbx), %xmm0
	movsd (%rbx), %xmm1
	movsd 8(%rbx), %xmm2
	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0
	mulsd one_third(%rip), %xmm0
	movsd %xmm0, (%r10)
	addq $8, %rbx
	addq $8, %r10
	decq %r9
	jnz .scalar_loop_phase1

.phase2_setup:
	# Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3)
	# Source: B, Destination: A
	# src_ptr = B + 1, dst_ptr = A + 1
	leaq 8(%r12), %rbx   # rbx = B + 8 (source)
	leaq 8(%r15), %r10   # r10 = A + 8 (destination)

	# Recalculate V_max and rem
	movq %r13, %r11
	shrq $3, %r11
	movq %r13, %r9
	andq $7, %r9

	cmpq $0, %r11
	jle .scalar_phase2

.vec_loop_phase2:
	vmovupd (%rbx), %ymm0
	vmovupd -8(%rbx), %ymm1
	vmovupd 8(%rbx), %ymm2
	vaddpd %ymm1, %ymm0, %ymm3
	vaddpd %ymm2, %ymm3, %ymm3
	vmulpd %ymm5, %ymm3, %ymm4
	vmovupd %ymm4, (%r10)
	addq $64, %rbx
	addq $64, %r10
	decq %r11
	jnz .vec_loop_phase2

.scalar_phase2:
	cmpq $0, %r9
	jle .outer_next

.scalar_loop_phase2:
	movsd -8(%rbx), %xmm0
	movsd (%rbx), %xmm1
	movsd 8(%rbx), %xmm2
	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0
	mulsd one_third(%rip), %xmm0
	movsd %xmm0, (%r10)
	addq $8, %rbx
	addq $8, %r10
	decq %r9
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

	.align 16
	.data
	.type one_third, @object
	.size one_third, 32
one_third:
	.long 1071103746, 1071103746
	.long 1071103746, 1071103746
	.long 1071103746, 1071103746
	.long 1071103746, 1071103746
