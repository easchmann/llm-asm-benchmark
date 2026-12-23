	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp
	subq $64, %rsp

	# System V AMD64 ABI for:
	# void gemver(long n, double alpha, double beta, double *A,
	#             const double *u1, const double *v1,
	#             const double *u2, const double *v2,
	#             double *w, double *x, const double *y, const double *z)
	# rdi = n, xmm0 = alpha, xmm1 = beta, rcx = A, rdx = u1,
	# r8 = v1, r9 = u2, [rsp+8]=v2, [rsp+16]=w, [rsp+24]=x,
	# [rsp+32]=y, [rsp+40]=z

	movq %rdi, %r14              # r14 = n
	movsd %xmm0, 48(%rsp)       # save alpha
	movsd %xmm1, 56(%rsp)       # save beta
	movq %rcx, %r12              # r12 = A
	movq %rdx, %r13              # r13 = u1
	movq %r8, %rbx               # rbx = v1
	movq %r9, %r8                # r8 = u2
	movq 8(%rbp), %r9            # r9 = v2
	movq 16(%rbp), %rax          # rax = w
	movq 24(%rbp), %rcx          # rcx = x
	movq 32(%rbp), %r11          # r11 = y
	movq 40(%rbp), %r10          # r10 = z
	movq %rax, 0(%rsp)           # save w pointer
	movq %rcx, 8(%rsp)           # save x pointer

	# ============================================================
	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================================
	movq $0, %rax
	cmpq %r14, %rax
	jge .step1_done

.step1_i_loop:
	movsd (%r13, %rax, 8), %xmm4
	movsd (%r8, %rax, 8), %xmm5
	movq %r14, %rcx
	imulq %rax, %rcx
	shlq $3, %rcx
	addq %r12, %rcx
	movq $0, %rdx
	cmpq %r14, %rdx
	jge .step1_i_next

.step1_j_loop:
	movsd (%rbx, %rdx, 8), %xmm6
	movsd (%r9, %rdx, 8), %xmm7
	mulsd %xmm6, %xmm4
	movsd %xmm5, %xmm2
	mulsd %xmm7, %xmm2
	addsd %xmm2, %xmm4
	movsd 0(%rcx, %rdx, 8), %xmm0
	addsd %xmm4, %xmm0
	movsd %xmm0, 0(%rcx, %rdx, 8)
	incq %rdx
	cmpq %r14, %rdx
	jl .step1_j_loop

.step1_i_next:
	incq %rax
	cmpq %r14, %rax
	jl .step1_i_loop

.step1_done:

	# ============================================================
	# Step 2: x[i] += beta * sum_j A[j][i] * y[j]
	# ============================================================
	movq 8(%rsp), %rcx           # rcx = x
	movq $0, %rax
	cmpq %r14, %rax
	jge .step2_done

.step2_i_loop:
	pxor %xmm6, %xmm6
	movq $0, %rdx
	cmpq %r14, %rdx
	jge .step2_i_next

.step2_j_loop:
	movq %r14, %rcx
	imulq %rdx, %rcx
	addq %rax, %rcx
	shlq $3, %rcx
	addq %r12, %rcx
	movsd (%rcx), %xmm7
	movsd (%r11, %rdx, 8), %xmm8
	mulsd %xmm8, %xmm7
	addsd %xmm7, %xmm6
	incq %rdx
	cmpq %r14, %rdx
	jl .step2_j_loop

.step2_i_next:
	movsd 56(%rsp), %xmm7
	mulsd %xmm7, %xmm6
	movq 8(%rsp), %rcx
	movsd (%rcx, %rax, 8), %xmm0
	addsd %xmm6, %xmm0
	movsd %xmm0, (%rcx, %rax, 8)
	incq %rax
	cmpq %r14, %rax
	jl .step2_i_loop

.step2_done:

	# ============================================================
	# Step 3: x[i] += z[i]
	# ============================================================
	movq 8(%rsp), %rcx           # rcx = x
	movq $0, %rax
	cmpq %r14, %rax
	jge .step3_done

.step3_loop:
	movsd (%r10, %rax, 8), %xmm6
	movsd (%rcx, %rax, 8), %xmm0
	addsd %xmm6, %xmm0
	movsd %xmm0, (%rcx, %rax, 8)
	incq %rax
	cmpq %r14, %rax
	jl .step3_loop

.step3_done:

	# ============================================================
	# Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
	# ============================================================
	movq 0(%rsp), %rax           # rax = w
	movq 8(%rsp), %rcx           # rcx = x
	movq $0, %r13                # i = 0
	cmpq %r14, %r13
	jge .step4_done

.step4_i_loop:
	pxor %xmm6, %xmm6
	movq %r14, %rcx
	imulq %r13, %rcx
	shlq $3, %rcx
	addq %r12, %rcx              # rcx = &A[i][0]
	movq $0, %rdx
	cmpq %r14, %rdx
	jge .step4_i_next

.step4_j_loop:
	movsd 0(%rcx, %rdx, 8), %xmm7
	movsd 0(%r11, %rdx, 8), %xmm8
	mulsd %xmm8, %xmm7
	addsd %xmm7, %xmm6
	incq %rdx
	cmpq %r14, %rdx
	jl .step4_j_loop

.step4_i_next:
	movsd 48(%rsp), %xmm7
	mulsd %xmm7, %xmm6
	movq 0(%rsp), %r11
	movsd (%r11, %r13, 8), %xmm0
	addsd %xmm6, %xmm0
	movsd %xmm0, (%r11, %r13, 8)
	incq %r13
	cmpq %r14, %r13
	jl .step4_i_loop

.step4_done:

	movq %rbp, %rsp
	addq $64, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	retq

	.size gemver, .-gemver
