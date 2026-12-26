	.text
	.globl gemver
	.type gemver, @function
	.align 16

gemver:
	# System V calling convention:
	# %rdi = n
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rsi = A
	# %rdx = u1
	# %rcx = v1
	# %r8  = u2
	# %r9  = v2
	# %r10 = w
	# 0(%rsp)   = x
	# 8(%rsp)   = y
	# 16(%rsp)  = z

	# Prologue
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	subq    $16, %rsp

	# Save alpha and beta
	movsd   %xmm0, 88(%rbp)
	movsd   %xmm1, 96(%rbp)

	# Load stack args
	movq    64(%rbp), %r14		# x
	movq    72(%rbp), %r12		# y
	movq    80(%rbp), %r13		# z

	# n is in %rdi
	movq    %rdi, %r15		# r15 = n

	# ============================================================
	# Step 1: A = A + u1*v1^T + u2*v2^T
	# A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================================

	# Outer loop: i from 0 to n-1
	movq    $0, %rbx		# i

.Lstep1_i_loop:
	cmpq    %r15, %rbx
	jge     .Lstep1_done

	# Load u1[i] and u2[i]
	movsd   0(%rdx, %rbx, 8), %xmm5		# u1[i]
	movsd   0(%r8, %rbx, 8), %xmm6		# u2[i]

	# Compute row pointer: A + i*n
	movq    %rbx, %rax
	imulq   %r15, %rax
	addq    %rsi, %rax		# rax = &A[i*n]

	# Inner loop: j from 0 to n-1, process 2 at a time
	movq    $0, %r11		# j

.Lstep1_j_loop:
	cmpq    %r15, %r11
	jge     .Lstep1_j_done

	# Check if we can process 2 elements
	movq    %r15, %rcx
	subq    %r11, %rcx		# rcx = remaining

	cmpq    $2, %rcx
	jl      .Lstep1_j_odd

	# Process 2 doubles
	movupd  0(%rcx, %r11, 8), %xmm2		# v1[j..j+1]
	movupd  0(%r9, %r11, 8), %xmm3		# v2[j..j+1]

	# u1[i] * v1[j..j+1] + u2[i] * v2[j..j+1]
	mulpd   %xmm5, %xmm2			# xmm2 = u1[i] * v1[j..j+1]
	mulpd   %xmm6, %xmm3			# xmm3 = u2[i] * v2[j..j+1]
	addpd   %xmm3, %xmm2			# xmm2 = sum

	# Load A[i*n + j..j+1], add, store
	movupd  0(%rax, %r11, 8), %xmm4
	addpd   %xmm2, %xmm4
	movupd  %xmm4, 0(%rax, %r11, 8)

	addq    $2, %r11
	jmp     .Lstep1_j_loop

.Lstep1_j_odd:
	# Process 1 double
	movsd   0(%rcx, %r11, 8), %xmm2		# v1[j]
	movsd   0(%r9, %r11, 8), %xmm3		# v2[j]

	# u1[i]*v1[j] + u2[i]*v2[j]
	movsd   %xmm2, %xmm4
	mulsd   %xmm5, %xmm4			# u1[i]*v1[j]
	movsd   %xmm3, %xmm2
	mulsd   %xmm6, %xmm2			# u2[i]*v2[j]
	addsd   %xmm2, %xmm4			# sum

	# Load A[i*n+j], add, store
	movsd   0(%rax, %r11, 8), %xmm3
	addsd   %xmm4, %xmm3
	movsd   %xmm3, 0(%rax, %r11, 8)

	addq    $1, %r11
	jmp     .Lstep1_j_loop

.Lstep1_j_done:
	addq    $1, %rbx		# i++
	jmp     .Lstep1_i_loop

.Lstep1_done:
	# ============================================================
	# Step 2: x = x + beta * A^T * y + z
	# x[i] += beta * (sum_j A[j*n+i] * y[j]) + z[i]
	# ============================================================

	# For each i (0 to n-1), compute dot product of column i of A with y
	# Vectorize: process 2 i's at a time

	movq    $0, %rbx		# i_vec

.Lstep2_i_loop:
	cmpq    %r15, %rbx
	jge     .Lstep2_done

	# Check if we have 2 elements to process
	movq    %r15, %rcx
	subq    %rbx, %rcx		# remaining i's
	cmpq    $2, %rcx
	jl      .Lstep2_one

	# Initialize dot product accumulator
	xorpd   %xmm2, %xmm2		# [0, 0]

	# j loop
	movq    $0, %r11		# j

.Lstep2_j_loop:
	cmpq    %r15, %r11
	jge     .Lstep2_j_done

	# offset = j*n + i_vec
	movq    %r11, %rax
	imulq   %r15, %rax
	addq    %rbx, %rax		# rax = j*n + i_vec

	# Load A[j*n + i_vec .. i_vec+1]
	movupd  0(%rsi, %rax, 8), %xmm3		# [A[j][i], A[j][i+1]]

	# Load y[j] and broadcast
	movsd   0(%r12, %r11, 8), %xmm4
	unpcklpd %xmm4, %xmm4			# [y[j], y[j]]

	mulpd   %xmm4, %xmm3			# [A[j][i]*y[j], A[j][i+1]*y[j]]
	addpd   %xmm3, %xmm2			# accumulate

	addq    $1, %r11
	jmp     .Lstep2_j_loop

.Lstep2_j_done:
	# Multiply by beta
	movsd   96(%rbp), %xmm4		# beta
	unpcklpd %xmm4, %xmm4		# [beta, beta]
	mulpd   %xmm4, %xmm2		# beta * dot

	# Process 2 elements
	# x[i..i+1] += beta*dot + z[i..i+1]
	movupd  0(%r14, %rbx, 8), %xmm3		# x[i..i+1]
	addpd   %xmm2, %xmm3			# x += beta*dot
	movupd  0(%r13, %rbx, 8), %xmm4		# z[i..i+1]
	addpd   %xmm4, %xmm3			# x += z
	movupd  %xmm3, 0(%r14, %rbx, 8)		# store x

	addq    $2, %rbx
	jmp     .Lstep2_i_loop

.Lstep2_one:
	# Only 1 element to process
	xorpd   %xmm2, %xmm2		# [0, 0]

	# j loop
	movq    $0, %r11		# j

.Lstep2_j_loop_one:
	cmpq    %r15, %r11
	jge     .Lstep2_j_done_one

	# offset = j*n + i
	movq    %r11, %rax
	imulq   %r15, %rax
	addq    %rbx, %rax		# rax = j*n + i

	# Load A[j*n + i]
	movsd   0(%rsi, %rax, 8), %xmm3		# A[j][i]

	# Load y[j]
	movsd   0(%r12, %r11, 8), %xmm4		# y[j]

	mulsd   %xmm4, %xmm3			# A[j][i] * y[j]
	addsd   %xmm3, %xmm2			# accumulate

	addq    $1, %r11
	jmp     .Lstep2_j_loop_one

.Lstep2_j_done_one:
	# Multiply by beta
	movsd   96(%rbp), %xmm4		# beta
	mulsd   %xmm4, %xmm2		# beta * dot

	# Process 1 element
	# x[i] += beta*dot + z[i]
	movsd   0(%r14, %rbx, 8), %xmm3		# x[i]
	addsd   %xmm2, %xmm3			# x += beta*dot
	movsd   0(%r13, %rbx, 8), %xmm4		# z[i]
	addsd   %xmm4, %xmm3			# x += z
	movsd   %xmm3, 0(%r14, %rbx, 8)		# store x

	addq    $1, %rbx
	jmp     .Lstep2_i_loop

.Lstep2_done:
	# ============================================================
	# Step 3: w = w + alpha * A * x
	# w[i] += alpha * (sum_j A[i*n+j] * x[j])
	# ============================================================

	# Vectorize: process 2 i's at a time
	movq    $0, %rbx		# i_vec

.Lstep3_i_loop:
	cmpq    %r15, %rbx
	jge     .Lstep3_done

	# Check if we have 2 elements to process
	movq    %r15, %rcx
	subq    %rbx, %rcx		# remaining i's
	cmpq    $2, %rcx
	jl      .Lstep3_one

	# Initialize dot product
	xorpd   %xmm2, %xmm2		# [0, 0]

	# j loop, process 2 at a time
	movq    $0, %r11		# j

.Lstep3_j_loop:
	cmpq    %r15, %r11
	jge     .Lstep3_j_done

	# Check if we can process 2 j's
	movq    %r15, %rcx
	subq    %r11, %rcx		# remaining j's
	cmpq    $2, %rcx
	jl      .Lstep3_j_one

	# Compute offsets for row i_vec and row i_vec+1
	movq    %rbx, %rax
	imulq   %r15, %rax		# rax = i_vec * n
	addq    %r11, %rax		# rax = i_vec*n + j

	# Load A[i_vec][j..j+1] and A[i_vec+1][j..j+1]
	movupd  0(%rsi, %rax, 8), %xmm3		# A[i_vec][j..j+1]
	addq    %r15, %rax		# rax = (i_vec+1)*n + j
	movupd  0(%rsi, %rax, 8), %xmm4		# A[i_vec+1][j..j+1]

	# Load x[j..j+1]
	movupd  0(%r14, %r11, 8), %xmm5		# x[j..j+1]

	# Compute:
	# row1_contrib = A1[j]*x[j] + A1[j+1]*x[j+1]
	# row2_contrib = A2[j]*x[j] + A2[j+1]*x[j+1]
	mulpd   %xmm5, %xmm3			# xmm3 = A1 * x
	mulpd   %xmm5, %xmm4			# xmm4 = A2 * x

	# We need:
	# low accumulator += A1[j]*x[j] + A1[j+1]*x[j+1]
	# high accumulator += A2[j]*x[j] + A2[j+1]*x[j+1]

	# Use horizontal addition approach
	# shufpd to get [A1[j+1]*x[j+1], A1[j]*x[j]]
	shufpd  $1, %xmm3, %xmm6
	addpd   %xmm6, %xmm3			# [A1[j]*x[j]+A1[j+1]*x[j+1], A1[j]*x[j]+A1[j+1]*x[j+1]]

	# shufpd to get [A2[j+1]*x[j+1], A2[j]*x[j]]
	shufpd  $1, %xmm4, %xmm7
	addpd   %xmm7, %xmm4			# [A2[j]*x[j]+A2[j+1]*x[j+1], A2[j]*x[j]+A2[j+1]*x[j+1]]

	# Add row1 contrib to low, row2 contrib to high
	# Extract low of xmm3 and low of xmm4
	movlpd  %xmm3, %xmm6			# low of row1 contrib
	pinsrd  $1, %xmm4, %xmm6		# high = row2 contrib low
	addpd   %xmm6, %xmm2			# accumulate

	addq    $2, %r11
	jmp     .Lstep3_j_loop

.Lstep3_j_one:
	# Only 1 j to process
	# Compute offset for row i_vec
	movq    %rbx, %rax
	imulq   %r15, %rax
	addq    %r11, %rax		# rax = i_vec*n + j

	# Load A[i_vec][j]
	movsd   0(%rsi, %rax, 8), %xmm3		# A[i_vec][j]

	# Load A[(i_vec+1)][j]
	movq    %rbx, %rax
	addq    $1, %rax
	imulq   %r15, %rax
	addq    %r11, %rax		# rax = (i_vec+1)*n + j
	movsd   0(%rsi, %rax, 8), %xmm4		# A[i_vec+1][j]

	# Load x[j]
	movsd   0(%r14, %r11, 8), %xmm5		# x[j]

	# row1_contrib = A[i_vec][j] * x[j]
	mulsd   %xmm5, %xmm3
	# row2_contrib = A[i_vec+1][j] * x[j]
	mulsd   %xmm5, %xmm4

	# Add to accumulator: low += row1, high += row2
	# Create [row1, row2]
	movlpd  %xmm3, %xmm6			# low = row1
	pinsrd  $1, %xmm4, %xmm6		# high = row2
	addpd   %xmm6, %xmm2			# accumulate

	addq    $1, %r11
	jmp     .Lstep3_j_loop

.Lstep3_j_done:
	# Multiply by alpha
	movsd   88(%rbp), %xmm4		# alpha
	unpcklpd %xmm4, %xmm4		# [alpha, alpha]
	mulpd   %xmm4, %xmm2		# alpha * dot

	# Process 2
	movupd  0(%r10, %rbx, 8), %xmm3		# w[i..i+1]
	addpd   %xmm2, %xmm3
	movupd  %xmm3, 0(%r10, %rbx, 8)

	addq    $2, %rbx
	jmp     .Lstep3_i_loop

.Lstep3_one:
	# Only 1 row to process
	xorpd   %xmm2, %xmm2		# [0, 0]

	# j loop, process 2 at a time
	movq    $0, %r11		# j

.Lstep3_j_loop_one:
	cmpq    %r15, %r11
	jge     .Lstep3_j_done_one

	# Check if we can process 2 j's
	movq    %r15, %rcx
	subq    %r11, %rcx		# remaining j's
	cmpq    $2, %rcx
	jl      .Lstep3_j_one_one

	# Compute offset for row i
	movq    %rbx, %rax
	imulq   %r15, %rax
	addq    %r11, %rax		# rax = i*n + j

	# Load A[i][j..j+1]
	movupd  0(%rsi, %rax, 8), %xmm3		# A[i][j..j+1]

	# Load x[j..j+1]
	movupd  0(%r14, %r11, 8), %xmm4		# x[j..j+1]

	mulpd   %xmm4, %xmm3			# A[i] * x

	# Horizontal add
	shufpd  $1, %xmm3, %xmm5
	addpd   %xmm5, %xmm3			# [sum, sum]

	# Add to accumulator (only use low)
	movlpd  %xmm3, %xmm5
	addpd   %xmm5, %xmm2			# accumulate

	addq    $2, %r11
	jmp     .Lstep3_j_loop_one

.Lstep3_j_one_one:
	# Only 1 j to process
	# Compute offset for row i
	movq    %rbx, %rax
	imulq   %r15, %rax
	addq    %r11, %rax		# rax = i*n + j

	# Load A[i][j]
	movsd   0(%rsi, %rax, 8), %xmm3		# A[i][j]

	# Load x[j]
	movsd   0(%r14, %r11, 8), %xmm4		# x[j]

	mulsd   %xmm4, %xmm3			# A[i][j] * x[j]
	addsd   %xmm3, %xmm2			# accumulate

	addq    $1, %r11
	jmp     .Lstep3_j_loop_one

.Lstep3_j_done_one:
	# Multiply by alpha
	movsd   88(%rbp), %xmm4		# alpha
	mulsd   %xmm4, %xmm2		# alpha * dot

	# Process 1
	movsd   0(%r10, %rbx, 8), %xmm3		# w[i]
	addsd   %xmm2, %xmm3
	movsd   %xmm3, 0(%r10, %rbx, 8)

	addq    $1, %rbx
	jmp     .Lstep3_i_loop

.Lstep3_done:
	# Epilogue
	addq    $16, %rsp
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size gemver, .-gemver
