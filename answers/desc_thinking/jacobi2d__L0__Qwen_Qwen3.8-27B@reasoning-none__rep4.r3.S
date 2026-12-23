	.text
	.globl jacobi2d
	.type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B
#
# Callee-saved registers: rbx, rbp, r12-r15

jacobi2d:
	# Check if tsteps <= 0, exit early
	cmpq $0, %rdi
	jle .Ldone

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Setup registers
	movq %rdi, %r12   # r12 = tsteps
	movq %rsi, %r13   # r13 = n
	movq %rdx, %r14   # r14 = A
	movq %rcx, %r15   # r15 = B

	# Check if n < 3 (no interior points)
	cmpl $3, %r13d
	jl .Ldone

	# n_inner = n - 2
	movq %r13, %r11
	subq $2, %r11     # r11 = n - 2

	# Store constant 0.2 on stack
	# 0.2 in IEEE 754 double: 0x3FC999999999999A
	movl $0x3fc99999, %eax
	shlq $32, %rax
	orl $0x9999999a, %eax
	movq %rax, 8(%rsp)  # store 0.2 on stack for reuse

.Louter_loop:
	movq $0, %r10      # loop counter t
.Ltime_step:
	# Phase 1: Compute B from A
	movq $1, %rax      # i = 1
.Linner_i_1:
	cmpq %r13, %rax
	jge .Lphase1_done  # if i >= n-1, done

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
	movq %rcx, %rdx
	addq %r13, %rdx     # rdx = i*n + j + n = (i+1)*n + j
	movsd 0(%r14, %rdx), %xmm3       # A[i+1][j]

	# A[i-1][j] is at (i-1)*n + j = i*n + j - n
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
	# rcx already has i*n+j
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

	# rcx already has i*n+j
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
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size jacobi2d, .-jacobi2d
