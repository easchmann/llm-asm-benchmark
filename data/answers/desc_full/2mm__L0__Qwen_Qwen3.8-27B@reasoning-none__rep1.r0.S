	.text
	.globl mm2
	.type mm2, @function
mm2:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $16, %rsp  # space for alpha, beta

	# Save alpha (xmm0) and beta (xmm1)
	movsd %xmm0, -24(%rbp)   # alpha
	movsd %xmm1, -32(%rbp)   # beta

	# Arguments:
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %rcx = nl
	# %r8  = tmp
	# %r9  = A
	# %r10 = B  (from [rbp+8])
	# %r11 = C  (from [rbp+16])
	# %r12 = D  (from [rbp+24])

	movq 8(%rbp), %r10      # B
	movq 16(%rbp), %r11     # C
	movq 24(%rbp), %r12     # D

	# Phase 1: compute tmp = alpha * A * B
	# for i in [0, ni)
	movq $0, %rbx           # i = 0
.Lp1_outer:
	cmpq %rdi, %rbx
	je .Lp1_done
	# i = %rbx
	movq $0, %r13           # j = 0
.Lp1_j:
	cmpq %rsi, %r13
	je .Lp1_next_i
	# j = %r13
	# tmp_idx = i * nj + j
	movq %rbx, %r14
	imulq %rsi, %r14        # r14 = i * nj
	addq %r13, %r14         # r14 = i*nj + j

	# acc = 0.0
	movsd $0.0, %xmm0

	# k loop
	movq $0, %r15           # k = 0
.Lp1_k:
	cmpq %rdx, %r15
	je .Lp1_k_done
	# A[i*nk + k]
	movq %rbx, %rax
	imulq %rdx, %rax        # rax = i * nk
	addq %r15, %rax         # rax = i*nk + k
	movsd (%r9,%rax,8), %xmm1   # xmm1 = A[i*nk+k]

	# B[k*nj + j]
	movq %r15, %rax
	imulq %rsi, %rax        # rax = k * nj
	addq %r13, %rax         # rax = k*nj + j
	mulsd (%r10,%rax,8), %xmm1  # xmm1 *= B[k*nj+j]

	# acc += alpha * xmm1
	movsd -24(%rbp), %xmm2  # alpha
	mulsd %xmm1, %xmm2       # xmm2 = alpha * A*B
	addsd %xmm2, %xmm0       # acc += alpha*A*B

	incq %r15
	jmp .Lp1_k

.Lp1_k_done:
	# store acc to tmp[r14]
	movsd %xmm0, (%r8,%r14,8)

	incq %r13
	jmp .Lp1_j

.Lp1_next_i:
	incq %rbx
	jmp .Lp1_outer

.Lp1_done:
	# Phase 2: D = beta * D + tmp * C
	# for i in [0, ni)
	movq $0, %rbx           # i = 0
.Lp2_outer:
	cmpq %rdi, %rbx
	je .Lp2_done
	# i = %rbx
	movq $0, %r13           # j = 0
.Lp2_j:
	cmpq %rcx, %r13
	je .Lp2_next_i
	# j = %r13
	# D_idx = i * nl + j
	movq %rbx, %r14
	imulq %rcx, %r14        # r14 = i * nl
	addq %r13, %r14         # r14 = i*nl + j

	# D[i*nl+j] *= beta
	movsd (%r12,%r14,8), %xmm0
	movsd -32(%rbp), %xmm1  # beta
	mulsd %xmm1, %xmm0      # xmm0 = beta * D[i*nl+j]

	# Accumulate tmp * C
	movq $0, %r15           # k = 0
.Lp2_k:
	cmpq %rsi, %r15
	je .Lp2_k_done
	# tmp[i*nj + k]
	movq %rbx, %rax
	imulq %rsi, %rax        # rax = i * nj
	addq %r15, %rax         # rax = i*nj + k
	movsd (%r8,%rax,8), %xmm2  # xmm2 = tmp[i*nj+k]

	# C[k*nl + j]
	movq %r15, %rax
	imulq %rcx, %rax        # rax = k * nl
	addq %r13, %rax         # rax = k*nl + j
	mulsd (%r11,%rax,8), %xmm2  # xmm2 *= C[k*nl+j]

	addsd %xmm2, %xmm0      # acc += tmp*C

	incq %r15
	jmp .Lp2_k

.Lp2_k_done:
	# store to D
	movsd %xmm0, (%r12,%r14,8)

	incq %r13
	jmp .Lp2_j

.Lp2_next_i:
	incq %rbx
	jmp .Lp2_outer

.Lp2_done:
	# Epilogue
	addq $16, %rsp
	movq %rbp, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
