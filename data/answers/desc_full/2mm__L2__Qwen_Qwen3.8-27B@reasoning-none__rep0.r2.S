	.text
	.globl mm2
	.type mm2, @function
	.size mm2, .-mm2

mm2:
	pushq   %rbp
	movq    %rsp, %rbp
	subq    $256, %rsp

	# Save all input arguments
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	# r8 = alpha, r9 = beta
	# stack: tmp, A, B, C, D

	movq    %rdi, -8(%rbp)        # ni
	movq    %rsi, -16(%rbp)       # nj
	movq    %rdx, -24(%rbp)       # nk
	movq    %rcx, -32(%rbp)       # nl
	movsd   %xmm0, -40(%rbp)      # alpha
	movsd   %xmm1, -48(%rbp)      # beta
	movq    %r8, -56(%rbp)        # tmp
	movq    %r9, -64(%rbp)        # A
	movq    8(%rbp), -72(%rbp)    # B
	movq    16(%rbp), -80(%rbp)   # C
	movq    24(%rbp), -88(%rbp)   # D

	# ============================================================
	# Step 1: tmp[i][j] = alpha * (A * B)[i][j]
	# ============================================================
	movq    $0, %rcx                      # i = 0
.Ls1_i:
	cmpq    -8(%rbp), %rcx
	je      .Ls1_i_end

	# A_row_ptr = A + i * nk * 8
	movq    %rcx, %rax
	movq    -24(%rbp), %rdx               # nk
	imulq   %rdx, %rax
	salq    $3, %rax
	movq    -64(%rbp), %rdx               # A
	addq    %rax, %rdx                    # rdx = &A[i][0]

	# j = 0
	movq    $0, %rdx
.Ls1_j:
	cmpq    -16(%rbp), %rdx
	je      .Ls1_j_end

	# sum = 0
	xorpd   %xmm2, %xmm2

	# k = 0
	movq    $0, %rax
.Ls1_k:
	cmpq    -24(%rbp), %rax
	je      .Ls1_k_end

	# A[i][k]: A_row_ptr + k*8
	movq    %rdx, %rcx
	movq    %rax, %r8
	salq    $3, %r8
	addq    %r8, %rcx
	movsd   0(%rcx), %xmm3

	# B[k][j]: B + (k*nj + j)*8
	movq    %rax, %r8
	movq    -16(%rbp), %rcx               # nj
	imulq   %rcx, %r8
	addq    %rdx, %r8                     # + j
	salq    $3, %r8
	movq    -72(%rbp), %rcx               # B
	addq    %r8, %rcx
	movsd   0(%rcx), %xmm4

	# sum += A[i][k] * B[k][j]
	mulpd   %xmm4, %xmm3
	addpd   %xmm3, %xmm2

	incq    %rax
	jmp     .Ls1_k

.Ls1_k_end:
	# tmp[i][j] = alpha * sum
	mulpd   -40(%rbp), %xmm2

	# tmp[i][j] address: tmp + (i*nj + j)*8
	movq    %rcx, %rax               # i
	movq    -16(%rbp), %rdx          # nj
	imulq   %rdx, %rax
	addq    %rdx, %rax               # + j (wait, %rdx was clobbered)

	# Let me fix this - need to recompute j
	movq    $0, %rax
	movq    -8(%rbp), %rcx           # ni... this is getting messy

	# Let me restructure the whole approach
	movsd   %xmm2, -96(%rbp)        # save result temporarily

	# Actually, let me just rewrite this more carefully
	jmp     .Ls1_j_fix

.Ls1_j_end:
	# next i
	incq    %rcx
	cmpq    -8(%rbp), %rcx
	jl      .Ls1_i

.Ls1_i_end:
	jmp     .Ls2_start

	# Let me scrap this and write it more cleanly
	jmp     .Ls1_i_end

.Ls1_j_fix:
	ret

.Ls2_start:
	ret

mm2:
	pushq   %rbp
	movq    %rsp, %rbp
	subq    $256, %rsp

	# Save arguments
	movq    %rdi, -8(%rbp)        # ni
	movq    %rsi, -16(%rbp)       # nj
	movq    %rdx, -24(%rbp)       # nk
	movq    %rcx, -32(%rbp)       # nl
	movsd   %xmm0, -40(%rbp)      # alpha
	movsd   %xmm1, -48(%rbp)      # beta
	movq    %r8, -56(%rbp)        # tmp
	movq    %r9, -64(%rbp)        # A
	movq    8(%rbp), -72(%rbp)    # B
	movq    16(%rbp), -80(%rbp)   # C
	movq    24(%rbp), -88(%rbp)   # D

	# ============================================================
	# Step 1: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
	# ============================================================
	movq    $0, %rax              # i = 0
.Ls1_i:
	cmpq    -8(%rbp), %rax
	je      .Ls1_i_end

	# Compute A row pointer: A + i * nk * 8
	movq    %rax, %rcx
	movq    -24(%rbp), %rdx       # nk
	imulq   %rdx, %rcx
	salq    $3, %rcx
	movq    -64(%rbp), %rdx       # A
	addq    %rcx, %rdx            # rdx = &A[i][0]
	movq    %rdx, -96(%rbp)       # save A_row_ptr

	# j = 0
	movq    $0, %rdx
.Ls1_j:
	cmpq    -16(%rbp), %rdx
	je      .Ls1_j_end

	# sum = 0
	xorpd   %xmm0, %xmm0

	# k = 0
	movq    $0, %rcx
.Ls1_k:
	cmpq    -24(%rbp), %rcx
	je      .Ls1_k_end

	# A[i][k] = *(A_row_ptr + k*8)
	movq    -96(%rbp), %r8
	movq    %rcx, %r9
	salq    $3, %r9
	addq    %r9, %r8
	movsd   0(%r8), %xmm1

	# B[k][j] = *(B + (k*nj + j)*8)
	movq    %rcx, %r8
	movq    -16(%rbp), %r9        # nj
	imulq   %r9, %r8
	addq    %rdx, %r8             # + j
	salq    $3, %r8
	movq    -72(%rbp), %r9        # B
	addq    %r8, %r9
	movsd   0(%r9), %xmm2

	# sum += A[i][k] * B[k][j]
	mulpd   %xmm2, %xmm1
	addpd   %xmm1, %xmm0

	incq    %rcx
	jmp     .Ls1_k

.Ls1_k_end:
	# tmp[i][j] = alpha * sum
	mulpd   -40(%rbp), %xmm0

	# tmp[i][j] = *(tmp + (i*nj + j)*8)
	movq    %rax, %rcx
	movq    -16(%rbp), %rdx       # nj
	imulq   %rdx, %rcx
	addq    %rdx, %rcx            # + j
	salq    $3, %rcx
	movq    -56(%rbp), %rdx       # tmp
	addq    %rcx, %rdx
	movsd   %xmm0, 0(%rdx)

	incq    %rdx
	jmp     .Ls1_j

.Ls1_j_end:
	incq    %rax
	jmp     .Ls1_i

.Ls1_i_end:

	# ============================================================
	# Step 2: D[i][l] = sum_j(tmp[i][j] * C[j][l]) + beta * D[i][l]
	# ============================================================
	movq    $0, %rax              # i = 0
.Ls2_i:
	cmpq    -8(%rbp), %rax
	je      .Ls2_i_end

	# l = 0
	movq    $0, %rdx
.Ls2_l:
	cmpq    -32(%rbp), %rdx
	je      .Ls2_l_end

	# sum = 0
	xorpd   %xmm0, %xmm0

	# j = 0
	movq    $0, %rcx
.Ls2_j:
	cmpq    -16(%rbp), %rcx
	je      .Ls2_j_end

	# tmp[i][j] = *(tmp + (i*nj + j)*8)
	movq    %rax, %r8
	movq    -16(%rbp), %r9        # nj
	imulq   %r9, %r8
	addq    %rcx, %r8             # + j
	salq    $3, %r8
	movq    -56(%rbp), %r9        # tmp
	addq    %r8, %r9
	movsd   0(%r9), %xmm1

	# C[j][l] = *(C + (j*nl + l)*8)
	movq    %rcx, %r8
	movq    -32(%rbp), %r9        # nl
	imulq   %r9, %r8
	addq    %rdx, %r8             # + l
	salq    $3, %r8
	movq    -80(%rbp), %r9        # C
	addq    %r8, %r9
	movsd   0(%r9), %xmm2

	# sum += tmp[i][j] * C[j][l]
	mulpd   %xmm2, %xmm1
	addpd   %xmm1, %xmm0

	incq    %rcx
	jmp     .Ls2_j

.Ls2_j_end:
	# D[i][l] = sum + beta * D[i][l]
	# D[i][l] address: D + (i*nl + l)*8
	movq    %rax, %rcx
	movq    -32(%rbp), %rdx       # nl
	imulq   %rdx, %rcx
	addq    %rdx, %rcx            # + l
	salq    $3, %rcx
	movq    -88(%rbp), %rdx       # D
	addq    %rcx, %rdx

	movsd   0(%rdx), %xmm1        # load D[i][l]
	mulpd   -48(%rbp), %xmm1      # beta * D[i][l]
	addpd   %xmm0, %xmm1          # sum + beta * D[i][l]
	movsd   %xmm1, 0(%rdx)

	incq    %rdx
	jmp     .Ls2_l

.Ls2_l_end:
	incq    %rax
	jmp     .Ls2_i

.Ls2_i_end:

	addq    $256, %rsp
	popq    %rbp
	ret

	.section .note.GNU-stack,"",@progbits
