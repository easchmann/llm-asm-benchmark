	.text
	.globl mm2
	.type mm2, @function
	.size mm2, .-mm2

mm2:
	pushq   %rbp
	movq    %rsp, %rbp
	subq    $144, %rsp

	# Save all input arguments
	movq    %rdi,  -8(%rbp)
	movq    %rsi,  -16(%rbp)
	movq    %rdx,  -24(%rbp)
	movq    %rcx,  -32(%rbp)
	movq    %r8,   -40(%rbp)
	movq    %r9,   -48(%rbp)
	movq    8(%rbp),  -56(%rbp)
	movq    16(%rbp), -64(%rbp)
	movq    24(%rbp), -72(%rbp)
	movapd  %xmm0,  -80(%rbp)
	movapd  %xmm1,  -88(%rbp)

	# ni  = -8(%rbp)
	# nj  = -16(%rbp)
	# nk  = -24(%rbp)
	# nl  = -32(%rbp)
	# tmp = -40(%rbp)
	# A   = -48(%rbp)
	# B   = -56(%rbp)
	# C   = -64(%rbp)
	# D   = -72(%rbp)
	# alpha = -80(%rbp)
	# beta  = -88(%rbp)

	# ============================================================
	# Step 1: tmp[i][j] = alpha * (A * B)[i][j]
	# ============================================================
	movq    $0, %rcx                      # i = 0
.Ls1_i:
	cmpq    -8(%rbp), %rcx
	je      .Ls1_i_end

	# i = %rcx, save i
	movq    %rcx, -96(%rbp)

	# A_row_ptr = A + i * nk * 8
	movq    %rcx, %rax
	movq    -24(%rbp), %rdx               # nk
	imulq   %rdx, %rax
	salq    $3, %rax
	movq    -48(%rbp), %rdx               # A
	addq    %rax, %rdx                    # rdx = &A[i][0]
	movq    %rdx, -104(%rbp)              # save A_row_ptr

	# j = 0
	movq    $0, %rdx
.Ls1_j:
	cmpq    -16(%rbp), %rdx
	je      .Ls1_j_end

	# j = %rdx, save j
	movq    %rdx, -112(%rbp)

	# sum = 0
	xorpd   %xmm2, %xmm2

	# k = 0
	movq    $0, %rax
.Ls1_k:
	cmpq    -24(%rbp), %rax
	je      .Ls1_k_end

	# A[i][k]: A_row_ptr + k*8
	movq    -104(%rbp), %rdx
	movq    %rax, %rcx
	salq    $3, %rcx
	addq    %rcx, %rdx
	movsd   0(%rdx), %xmm3

	# B[k][j]: B + (k*nj + j)*8
	movq    %rax, %rcx
	movq    -16(%rbp), %rdx               # nj
	imulq   %rdx, %rcx
	movq    -112(%rbp), %rdx              # j
	addq    %rdx, %rcx
	salq    $3, %rcx
	movq    -56(%rbp), %rdx               # B
	addq    %rcx, %rdx
	movsd   0(%rdx), %xmm4

	# sum += A[i][k] * B[k][j]
	mulpd   %xmm4, %xmm3
	addpd   %xmm3, %xmm2

	incq    %rax
	jmp     .Ls1_k

.Ls1_k_end:
	# tmp[i][j] = alpha * sum
	mulpd   -80(%rbp), %xmm2

	# tmp[i][j] address: tmp + (i*nj + j)*8
	movq    -96(%rbp), %rax               # i
	movq    -16(%rbp), %rdx               # nj
	imulq   %rdx, %rax
	movq    -112(%rbp), %rdx              # j
	addq    %rdx, %rax
	salq    $3, %rax
	movq    -40(%rbp), %rdx               # tmp
	addq    %rax, %rdx
	movsd   %xmm2, 0(%rdx)

	# next j
	incq    %rdx
	cmpq    -16(%rbp), %rdx
	jl      .Ls1_j

.Ls1_j_end:
	# next i
	incq    %rcx
	cmpq    -8(%rbp), %rcx
	jl      .Ls1_i

.Ls1_i_end:

	# ============================================================
	# Step 2: D[i][l] += sum_{j} tmp[i][j] * C[j][l]
	#         i.e., D[i][l] = (tmp*C)[i][l] + beta * D[i][l]
	# ============================================================
	movq    $0, %rcx                      # i = 0
.Ls2_i:
	cmpq    -8(%rbp), %rcx
	je      .Ls2_i_end

	# i = %rcx
	movq    %rcx, -120(%rbp)

	# l = 0
	movq    $0, %rdx
.Ls2_l:
	cmpq    -32(%rbp), %rdx
	je      .Ls2_l_end

	# l = %rdx
	movq    %rdx, -128(%rbp)

	# sum = 0
	xorpd   %xmm2, %xmm2

	# j = 0
	movq    $0, %rax
.Ls2_j:
	cmpq    -16(%rbp), %rax
	je      .Ls2_j_end

	# tmp[i][j]: tmp + (i*nj + j)*8
	movq    -120(%rbp), %rcx              # i
	movq    -16(%rbp), %rdx               # nj
	imulq   %rdx, %rcx
	movq    %rax, %rdx                    # j
	addq    %rdx, %rcx
	salq    $3, %rcx
	movq    -40(%rbp), %rdx               # tmp
	addq    %rcx, %rdx
	movsd   0(%rdx), %xmm3

	# C[j][l]: C + (j*nl + l)*8
	movq    %rax, %rcx
	movq    -32(%rbp), %rdx               # nl
	imulq   %rdx, %rcx
	movq    -128(%rbp), %rdx              # l
	addq    %rdx, %rcx
	salq    $3, %rcx
	movq    -64(%rbp), %rdx               # C
	addq    %rcx, %rdx
	movsd   0(%rdx), %xmm4

	# sum += tmp[i][j] * C[j][l]
	mulpd   %xmm4, %xmm3
	addpd   %xmm3, %xmm2

	incq    %rax
	jmp     .Ls2_j

.Ls2_j_end:
	# D[i][l] = sum + beta * D[i][l]
	# Load D[i][l]
	movq    -120(%rbp), %rax              # i
	movq    -32(%rbp), %rdx               # nl
	imulq   %rdx, %rax
	movq    -128(%rbp), %rdx              # l
	addq    %rdx, %rax
	salq    $3, %rax
	movq    -72(%rbp), %rdx               # D
	addq    %rax, %rdx
	movsd   0(%rdx), %xmm3

	# D[i][l] = sum + beta * D[i][l]
	mulpd   -88(%rbp), %xmm3              # beta * D[i][l]
	addpd   %xmm2, %xmm3                  # sum + beta * D[i][l]
	movsd   %xmm3, 0(%rdx)

	# next l
	incq    %rdx
	cmpq    -32(%rbp), %rdx
	jl      .Ls2_l

.Ls2_l_end:
	# next i
	incq    %rcx
	cmpq    -8(%rbp), %rcx
	jl      .Ls2_i

.Ls2_i_end:

	addq    $144, %rsp
	popq    %rbp
	ret
