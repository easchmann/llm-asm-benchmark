	.text
	.globl jacobi1d
	.type jacobi1d, @function

jacobi1d:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	# 4 pushes = 32 bytes. Stack aligned (assuming entry aligned).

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

	# Save n in r14
	movq %rsi, %r14

	# Compute M = n - 2
	leaq -2(%rsi), %r13  # r13 = M = n - 2

	# Initialize pointers
	# pA = A + 1 (element index 1)
	# pB = B + 1 (element index 1)
	leaq 8(%rdx), %rbx   # rbx = A + 8 bytes (index 1)
	leaq 8(%rcx), %r12   # r12 = B + 8 bytes (index 1)

	# Load constant 1/3.0 into ymm5
	vmovupd %ymm5, one_third(%rip)

	# Outer loop: tsteps iterations
.align 16
.outer_loop:
	# Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3) for i=1..n-2
	# Reset pointers for this phase
	# rbx points to A[1], r12 points to B[1]
	# We need V_max = M / 8, rem = M % 8

	movq %r13, %r15
	shrq $3, %r15          # r15 = V_max = M >> 3 = M / 8
	movq %r13, %r14
	andq $7, %r14          # r14 = rem = M & 7 = M % 8

	# Vector loop for V_max iterations
	movq %rbx, %r13        # save current pA in r13 temporarily? No, we use rbx as pointer.
	# Actually, let's use a separate register for loop counter.
	# We have r15 = V_max, r14 = rem.
	# Use r13 as a temp for pointer? No, rbx is pA, r12 is pB.

	cmpq $0, %r15
	jle .scalar_phase1

.vec_loop_phase1:
	vmovupd (%rbx), %ymm0
	vmovupd -8(%rbx), %ymm1
	vmovupd 8(%rbx), %ymm2
	vaddpd %ymm1, %ymm0, %ymm3
	vaddpd %ymm2, %ymm3, %ymm3
	vmulpd %ymm5, %ymm3, %ymm4
	vmovupd %ymm4, (%r12)
	addq $64, %rbx
	addq $64, %r12
	decq %r15
	jnz .vec_loop_phase1

.scalar_phase1:
	cmpq $0, %r14
	jle .phase2_setup

.scalar_loop_phase1:
	movsd -8(%rbx), %xmm0
	movsd (%rbx), %xmm1
	movsd 8(%rbx), %xmm2
	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0
	mulsd one_third(%rip), %xmm0
	movsd %xmm0, (%r12)
	addq $8, %rbx
	addq $8, %r12
	decq %r14
	jnz .scalar_loop_phase1

.phase2_setup:
	# Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3) for i=1..n-2
	# Now B is source, A is destination.
	# Reset pointers: src = B[1], dst = A[1]
	leaq 8(%rcx), %rbx   # rbx = B + 8 (source)
	leaq 8(%rdx), %r12   # r12 = A + 8 (destination)

	# Same V_max and rem calculation (M hasn't changed)
	# We still have V_max and rem? No, we modified r15 and r14 in phase 1.
	# Recalculate:
	movq %r13, %r15
	shrq $3, %r15
	movq %r13, %r14
	andq $7, %r14

	cmpq $0, %r15
	jle .scalar_phase2

.vec_loop_phase2:
	vmovupd (%rbx), %ymm0
	vmovupd -8(%rbx), %ymm1
	vmovupd 8(%rbx), %ymm2
	vaddpd %ymm1, %ymm0, %ymm3
	vaddpd %ymm2, %ymm3, %ymm3
	vmulpd %ymm5, %ymm3, %ymm4
	vmovupd %ymm4, (%r12)
	addq $64, %rbx
	addq $64, %r12
	decq %r15
	jnz .vec_loop_phase2

.scalar_phase2:
	cmpq $0, %r14
	jle .outer_next

.scalar_loop_phase2:
	movsd -8(%rbx), %xmm0
	movsd (%rbx), %xmm1
	movsd 8(%rbx), %xmm2
	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0
	mulsd one_third(%rip), %xmm0
	movsd %xmm0, (%r12)
	addq $8, %rbx
	addq $8, %r12
	decq %r14
	jnz .scalar_loop_phase2

.outer_next:
	decq %rdi
	jnz .outer_loop

.done:
	popa
	addq $16, %rsp
	ret

	.align 16
	.data
	.type one_third, @object
	.size one_third, 32
one_third:
	# 8 copies of 1/3.0 in 256 bits
	.long 1071103746, 1071103746
	.long 1071103746, 1071103746
	.long 1071103746, 1071103746
	.long 1071103746, 1071103746
