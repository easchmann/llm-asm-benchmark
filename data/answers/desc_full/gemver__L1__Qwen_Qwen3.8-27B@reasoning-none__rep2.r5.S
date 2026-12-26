	.text
	.globl gemver
	.type gemver, @function

gemver:
	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp

	# At entry (System V AMD64 ABI):
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rcx = A
	# rdx = u1
	# r8 = v1
	# r9 = u2
	# [rsp] = v2
	# [rsp+8] = w
	# [rsp+16] = x
	# [rsp+24] = y
	# [rsp+32] = z

	# Load stack arguments
	movq 0(%rbp), %r10       # r10 = v2
	movq 8(%rbp), %r11       # r11 = w
	movq 16(%rbp), %r12      # r12 = x
	movq 24(%rbp), %r13      # r13 = y
	movq 32(%rbp), %r14      # r14 = z

	# Save alpha and beta
	subq $16, %rsp
	movsd %xmm0, 0(%rsp)     # save alpha
	movsd %xmm1, 8(%rsp)     # save beta

	# Assign registers
	movq %rdi, %rax          # rax = n
	movq %rcx, %rbx          # rbx = A
	# rdx = u1
	# r8 = v1
	# r9 = u2
	# r10 = v2
	# r11 = w
	# r12 = x
	# r13 = y
	# r14 = z

	# ============================================================
	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================================
	movq $0, %rcx            # i = 0
	cmpq %rax, %rcx
	jge .Lstep1_done

.Lstep1_i_loop:
	movsd (%rdx, %rcx, 8), %xmm4    # u1[i]
	movsd (%r9, %rcx, 8), %xmm5     # u2[i]

	# Compute row pointer: A + i*n*8
	movq %rax, %r15
	imulq %rcx, %r15
	shlq $3, %r15
	leaq (%rbx, %r15), %rsi         # rsi points to A[i][0]

	movq $0, %rdi                  # j = 0
	cmpq %rax, %rdi
	jge .Lstep1_i_next

.Lstep1_j_loop:
	movsd (%r8, %rdi, 8), %xmm6    # v1[j]
	movsd (%r10, %rdi, 8), %xmm7   # v2[j]

	movsd %xmm6, %xmm0
	mulsd %xmm4, %xmm0              # u1[i] * v1[j]
	movsd %xmm7, %xmm1
	mulsd %xmm5, %xmm1              # u2[i] * v2[j]
	addsd %xmm1, %xmm0              # sum

	movsd (%rsi, %rdi, 8), %xmm2   # A[i][j]
	addsd %xmm0, %xmm2              # A[i][j] + sum
	movsd %xmm2, (%rsi, %rdi, 8)

	incq %rdi
	cmpq %rax, %rdi
	jl .Lstep1_j_loop

.Lstep1_i_next:
	incq %rcx
	cmpq %rax, %rcx
	jl .Lstep1_i_loop

.Lstep1_done:

	# ============================================================
	# Step 2: x[i] += beta * sum over j of A[j][i] * y[j]
	# ============================================================
	movsd 8(%rsp), %xmm5            # load beta
	movq $0, %rcx                    # i = 0
	cmpq %rax, %rcx
	jge .Lstep2_done

.Lstep2_i_loop:
	# Compute sum over j of A[j][i] * y[j]
	movsd $0.0, %xmm0
	movq $0, %rdi                    # j = 0
	cmpq %rax, %rdi
	jge .Lstep2_i_sum_done

.Lstep2_j_loop:
	# A[j][i] is at A + j*n + i
	movq %rax, %r15
	imulq %rdi, %r15
	shlq $3, %r15
	leaq (%rbx, %r15), %rsi
	addq %rcx, %rsi

	movsd (%rsi, %rcx, 8), %xmm1    # A[j][i]
	movsd (%r13, %rdi, 8), %xmm2    # y[j]
	mulsd %xmm2, %xmm1              # A[j][i] * y[j]
	addsd %xmm1, %xmm0              # accumulate sum

	incq %rdi
	cmpq %rax, %rdi
	jl .Lstep2_j_loop

.Lstep2_i_sum_done:
	# x[i] += beta * sum
	mulsd %xmm5, %xmm0              # beta * sum
	movsd (%r12, %rcx, 8), %xmm1    # x[i]
	addsd %xmm0, %xmm1              # x[i] + beta * sum
	movsd %xmm1, (%r12, %rcx, 8)

	incq %rcx
	cmpq %rax, %rcx
	jl .Lstep2_i_loop

.Lstep2_done:

	# ============================================================
	# Step 3: x[i] += z[i]
	# ============================================================
	movq $0, %rcx
	cmpq %rax, %rcx
	jge .Lstep3_done

.Lstep3_i_loop:
	movsd (%r14, %rcx, 8), %xmm0    # z[i]
	movsd (%r12, %rcx, 8), %xmm1    # x[i]
	addsd %xmm0, %xmm1              # x[i] + z[i]
	movsd %xmm1, (%r12, %rcx, 8)

	incq %rcx
	cmpq %rax, %rcx
	jl .Lstep3_i_loop

.Lstep3_done:

	# ============================================================
	# Step 4: w[i] += alpha * sum over j of A[i][j] * x[j]
	# ============================================================
	movsd 0(%rsp), %xmm5            # load alpha
	movq $0, %rcx                    # i = 0
	cmpq %rax, %rcx
	jge .Lstep4_done

.Lstep4_i_loop:
	# Compute sum over j of A[i][j] * x[j]
	movsd $0.0, %xmm0
	movq $0, %rdi                    # j = 0
	cmpq %rax, %rdi
	jge .Lstep4_i_sum_done

.Lstep4_j_loop:
	# A[i][j] is at A + i*n + j
	movq %rax, %r15
	imulq %rcx, %r15
	shlq $3, %r15
	leaq (%rbx, %r15), %rsi

	movsd (%rsi, %rdi, 8), %xmm1    # A[i][j]
	movsd (%r12, %rdi, 8), %xmm2    # x[j]
	mulsd %xmm2, %xmm1              # A[i][j] * x[j]
	addsd %xmm1, %xmm0              # accumulate sum

	incq %rdi
	cmpq %rax, %rdi
	jl .Lstep4_j_loop

.Lstep4_i_sum_done:
	# w[i] += alpha * sum
	mulsd %xmm5, %xmm0              # alpha * sum
	movsd (%r11, %rcx, 8), %xmm1    # w[i]
	addsd %xmm0, %xmm1              # w[i] + alpha * sum
	movsd %xmm1, (%r11, %rcx, 8)

	incq %rcx
	cmpq %rax, %rcx
	jl .Lstep4_i_loop

.Lstep4_done:

	# Epilogue
	addq $16, %rsp
	movq %rbp, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	retq

	.size gemver, .-gemver
