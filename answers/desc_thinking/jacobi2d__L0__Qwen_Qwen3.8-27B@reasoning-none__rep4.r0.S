	.text
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	# Parameters:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A (pointer)
	# %rcx = B (pointer)

	# Check if tsteps > 0
	cmpq $0, %rdi
	jle .Ldone

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Setup
	movq %rdi, %r12   # r12 = tsteps
	movq %rsi, %r13   # r13 = n
	movq %rdx, %r14   # r14 = A
	movq %rcx, %r15   # r15 = B

	# n_inner = n - 2 (number of interior points in each dimension)
	movq %r13, %r11
	decq %r11
	decq %r11        # r11 = n - 2

	# Check if n_inner > 0
	cmpq $0, %r11
	jle .Ldone

	# Preload constant 0.2
	# 0.2 in IEEE 754 double: 0x3FC999999999999A
	movq $0x3fc999999999999a, %xmm6
	movsd %xmm6, 8(%rsp)  # store 0.2 on stack for reuse

.Louter_loop:
	movq $0, %r10      # loop counter t
.Ltime_step:
	# Phase 1: Compute B from A
	movq $1, %rax      # i = 1
.Linner_i_1:
	cmpq %r13, %rax
	jge .Lphase1_done  # if i >= n-1, done (actually i goes up to n-2, but we check i < n-1 which means i <= n-2)
	# Actually the loop is: for i = 1; i < n-1; i++
	# So i ranges from 1 to n-2 inclusive

	movq $1, %rbx      # j = 1
.Linner_j_1:
	cmpq %r13, %rbx
	jge .Lnext_i_1     # if j >= n-1, next i

	# Compute offset for A[i][j]
	# offset = i * n + j
	movq %rax, %rcx
	imulq %r13, %rcx    # rcx = i * n
	addq %rbx, %rcx     # rcx = i * n + j

	# Load A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
	# All relative to A base at %r14
	movsd 0(%r14, %rcx), %xmm0       # A[i][j]
	movsd -8(%r14, %rcx), %xmm1      # A[i][j-1]
	movsd 8(%r14, %rcx), %xmm2       # A[i][j+1]
	# A[i+1][j] is at (i+1)*n + j = i*n + j + n
	addq %r13, %rcx
	addq %r13, %rcx  # wait, that's not right. Let me recompute.

	# Let me redo this more carefully.
	# base_A = r14
	# idx = i*n + j (stored in rcx originally)
	# A[i][j] at base + idx
	# A[i][j-1] at base + idx - 8
	# A[i][j+1] at base + idx + 8
	# A[i+1][j] at base + idx + n*8
	# A[i-1][j] at base + idx - n*8

	# I already modified rcx, so let me recompute.
	movq %rax, %rcx
	imulq %r13, %rcx
	addq %rbx, %rcx     # rcx = i*n + j

	movsd 0(%r14, %rcx), %xmm0       # A[i][j]
	movsd -8(%r14, %rcx), %xmm1      # A[i][j-1]
	movsd 8(%r14, %rcx), %xmm2       # A[i][j+1]
	lea (%r13, %rcx, 8), %rdx        # rdx = i*n+j + n (for A[i+1][j])
	# Wait, lea with scaling: lea reg, (base, index, scale). That's 8*n? No.
	# I want to compute rcx + n for the offset. Let me use a separate register.
	movq %rcx, %rdx
	addq %r13, %rdx     # rdx = i*n + j + n = (i+1)*n + j
	movsd 0(%r14, %rdx), %xmm3       # A[i+1][j]
	# For A[i-1][j]: rcx - n
	movq %rcx, %rdx
	subq %r13, %rdx     # rdx = i*n + j - n = (i-1)*n + j
	movsd 0(%r14, %rdx), %xmm4       # A[i-1][j]

	# Sum them up
	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0
	addsd %xmm3, %xmm0
	addsd %xmm4, %xmm0

	# Multiply by 0.2
	mulsd 8(%rsp), %xmm0

	# Store to B[i][j]
	movq %rax, %rcx
	imulq %r13, %rcx
	addq %rbx, %rcx
	movsd %xmm0, 0(%r15, %rcx)

	incq %rbx
	jmp .Linner_j_1

.Lnext_i_1:
	incq %rax
	jmp .Linner_i_1

.Lphase1_done:
	# Phase 2: Compute A from B
	movq $1, %rax
.Linner_i_2:
	cmpq %r13, %rax
	jge .Lphase2_done

	movq $1, %rbx
.Linner_j_2:
	cmpq %r13, %rbx
	jge .Lnext_i_2

	movq %rax, %rcx
	imulq %r13, %rcx
	addq %rbx, %rcx     # rcx = i*n + j

	movsd 0(%r15, %rcx), %xmm0       # B[i][j]
	movsd -8(%r15, %rcx), %xmm1      # B[i][j-1]
	movsd 8(%r15, %rcx), %xmm2       # B[i][j+1]
	movq %rcx, %rdx
	addq %r13, %rdx
	movsd 0(%r15, %rdx), %xmm3       # B[i+1][j]
	movq %rcx, %rdx
	subq %r13, %rdx
	movsd 0(%r15, %rdx), %xmm4       # B[i-1][j]

	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0
	addsd %xmm3, %xmm0
	addsd %xmm4, %xmm0

	mulsd 8(%rsp), %xmm0

	movq %rax, %rcx
	imulq %r13, %rcx
	addq %rbx, %rcx
	movsd %xmm0, 0(%r14, %rcx)

	incq %rbx
	jmp .Linner_j_2

.Lnext_i_2:
	incq %rax
	jmp .Linner_i_2

.Lphase2_done:
	# Next time step
	addq $1, %r10
	cmpq %r12, %r10
	jl .Ltime_step

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size jacobi2d, .-jacobi2d
