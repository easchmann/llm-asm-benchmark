	.text
	.globl mm2
	.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V AMD64 ABI:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %xmm0 = alpha
#   %xmm1 = beta
#   8(%rsp)  = tmp
#   16(%rsp) = A
#   24(%rsp) = B
#   32(%rsp) = C
#   40(%rsp) = D

mm2:
	# Prologue: save callee-saved registers and set up stack frame
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r8
	pushq   %r9
	pushq   %r10
	pushq   %r11

	# Map arguments to callee-saved/scratch registers
	movq    %rdi, %r12    # ni
	movq    %rsi, %r13    # nj
	movq    %rdx, %r14    # nk
	movq    %rcx, %r15    # nl

	# Load stack arguments (adjusted for 10 pushes = 80 bytes)
	movq    80(%rsp), %r8    # tmp
	movq    88(%rsp), %r9    # A
	movq    96(%rsp), %r10   # B
	movq    104(%rsp), %r11  # C
	movq    112(%rsp), %rbx  # D

	# Save alpha and beta in xmm2 and xmm3 for repeated use
	vmovsd  %xmm0, %xmm2   # alpha
	vmovsd  %xmm1, %xmm3   # beta

	# ------------------------------------------------------------------
	# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
	# A is ni x nk, B is nk x nj, tmp is ni x nj
	# Row-major: A[i][k] at A + i*(nk*8) + k*8
	#            B[k][j] at B + k*(nj*8) + j*8
	#            tmp[i][j] at tmp + i*(nj*8) + j*8
	# ------------------------------------------------------------------
	movq    $0, %rsi        # i = 0

.Lp1_i:
	cmpq    %r12, %rsi
	jge     .Lp2_start      # if i >= ni, go to phase 2

	# Precompute row offsets
	movq    %r14, %rax
	salq    $3, %rax        # nk * 8
	imulq   %rsi, %rax      # (nk * 8) * i
	leaq    (%r9, %rax), %rdx   # rdx = pointer to A[i][0]

	movq    %r13, %rax
	salq    $3, %rax        # nj * 8
	imulq   %rsi, %rax      # (nj * 8) * i
	leaq    (%r8, %rax), %rcx  # rcx = pointer to tmp[i][0]

	# Precompute B row stride in bytes
	movq    %r13, %rax
	salq    $3, %rax        # B_row_stride = nj * 8
	movq    %rax, %r15      # r15 = B row stride (temporary, will reload later)

	movq    $0, %rdi        # j = 0

.Lp1_j:
	cmpq    %r13, %rdi
	jge     .Lp1_next_i     # if j >= nj, next i

	# acc = 0.0
	vxorps  %xmm4, %xmm4, %xmm4

	movq    $0, %rax        # k = 0

.Lp1_k:
	cmpq    %r14, %rax
	jge     .Lp1_store      # if k >= nk, store result

	# a = A[i][k] = *(rdx + k*8)
	movsd   (%rdx, %rax, 8), %xmm5

	# b = B[k][j] = *(r10 + k*(nj*8) + j*8)
	# Recompute B offset: k * (nj*8) + j*8
	movq    %r13, %rbp      # nj
	salq    $3, %rbp        # nj * 8
	imulq   %rax, %rbp      # k * (nj * 8)
	leaq    (%rbp, %rdi, 8), %rbp  # k*(nj*8) + j*8

	movsd   (%r10, %rbp), %xmm6   # b = B[k][j]

	# acc += a * b
	vmulsd  %xmm5, %xmm6, %xmm6
	vaddsd  %xmm6, %xmm4, %xmm4

	incl    %eax
	jmp     .Lp1_k

.Lp1_store:
	# result = alpha * acc
	vmulsd  %xmm2, %xmm4, %xmm4

	# tmp[i][j] = result
	vmovsd  %xmm4, (%rcx, %rdi, 8)

	incl    %edi
	jmp     .Lp1_j

.Lp1_next_i:
	incl    %esi
	jmp     .Lp1_i

	# ------------------------------------------------------------------
	# Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
	# tmp is ni x nj, C is nj x nl, D is ni x nl
	# Row-major: tmp[i][k] at tmp + i*(nj*8) + k*8
	#            C[k][j] at C + k*(nl*8) + j*8
	#            D[i][j] at D + i*(nl*8) + j*8
	# ------------------------------------------------------------------
.Lp2_start:
	movq    $0, %rsi        # i = 0

.Lp2_i:
	cmpq    %r12, %rsi
	jge     .Lend           # if i >= ni, done

	# tmp_row_ptr = tmp + i * (nj * 8)
	movq    %r13, %rax
	salq    $3, %rax        # nj * 8
	imulq   %rsi, %rax      # (nj * 8) * i
	leaq    (%r8, %rax), %rcx  # rcx = pointer to tmp[i][0]

	# D_row_ptr = D + i * (nl * 8)
	movq    %r15, %rax
	salq    $3, %rax        # nl * 8
	imulq   %rsi, %rax      # (nl * 8) * i
	leaq    (%rbx, %rax), %rdx  # rdx = pointer to D[i][0]

	# Precompute C row stride
	movq    %r15, %rax
	salq    $3, %rax        # nl * 8
	movq    %rax, %r14      # r14 = C row stride (temporary)

	movq    $0, %rdi        # j = 0

.Lp2_j:
	cmpq    %r15, %rdi
	jge     .Lp2_next_i     # if j >= nl, next i

	# d_val = D[i][j]
	movsd   (%rdx, %rdi, 8), %xmm4

	# d_val *= beta
	vmulsd  %xmm3, %xmm4, %xmm4

	# acc = 0.0
	vxorps  %xmm5, %xmm5, %xmm5

	movq    $0, %rax        # k = 0

.Lp2_k:
	cmpq    %r13, %rax
	jge     .Lp2_store      # if k >= nj, store result

	# t = tmp[i][k] = *(rcx + k*8)
	movsd   (%rcx, %rax, 8), %xmm6

	# c = C[k][j] = *(r11 + k*(nl*8) + j*8)
	movq    %r15, %rbp      # nl
	salq    $3, %rbp        # nl * 8
	imulq   %rax, %rbp      # k * (nl * 8)
	leaq    (%rbp, %rdi, 8), %rbp  # k*(nl*8) + j*8

	movsd   (%r11, %rbp), %xmm7   # c = C[k][j]

	# acc += t * c
	vmulsd  %xmm6, %xmm7, %xmm7
	vaddsd  %xmm7, %xmm5, %xmm5

	incl    %eax
	jmp     .Lp2_k

.Lp2_store:
	# d_val += acc
	vaddsd  %xmm5, %xmm4, %xmm4

	# D[i][j] = d_val
	vmovsd  %xmm4, (%rdx, %rdi, 8)

	incl    %edi
	jmp     .Lp2_j

.Lp2_next_i:
	incl    %esi
	jmp     .Lp2_i

	# ------------------------------------------------------------------
	# Epilogue
	# ------------------------------------------------------------------
.Lend:
	popq    %r11
	popq    %r10
	popq    %r9
	popq    %r8
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	vzeroupper
	ret

	.size mm2, .-mm2

	.section .note.GNU-stack,"",@progbits
