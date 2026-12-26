.section .text
.globl gemm
.type gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# C = beta*C + alpha*A*B, all matrices row-major.
gemm:
    pushq   %rbx                    # rbx is callee-saved

    # ------------------------------------------------------------
    # Register setup (System V AMD64 ABI):
    #   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    #   xmm0 = alpha, xmm1 = beta
    # ------------------------------------------------------------
    movq    %rsi, %rbx              # rbx = nj
    andq    $-4, %rbx               # rbx = nj_vec = nj & -4 (multiple of 4)
    movq    %rdx, %r11              # r11 = nk (constant)
    vbroadcastsd %xmm1, %ymm5       # ymm5 = beta broadcast (for vector scaling)
    # xmm0 (alpha) and xmm1 (beta) remain unchanged for scalar parts

    # ------------------------------------------------------------
    # Outer loop over rows of C (i = 0 .. ni-1)
    # ------------------------------------------------------------
    testq   %rdi, %rdi
    jz      .Lend_rows

.Lrow_loop:
    # r10 will point to the current row of B (starts at B for k=0)
    movq    %r9, %r10

    # ---- Scale current row of C by beta -----------------------
    xorq    %rax, %rax              # j = 0
    testq   %rbx, %rbx
    jz      .Lscalar_beta

.Lvec_beta:                         # vector part (4 doubles per iteration)
    vmovupd (%rcx,%rax,8), %ymm3    # load C[i][j..j+3]
    vmulpd  %ymm5, %ymm3, %ymm3     # multiply by beta
    vmovupd %ymm3, (%rcx,%rax,8)    # store back
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec_beta

.Lscalar_beta:                      # scalar remainder
    cmpq    %rsi, %rax
    jge     .Lbeta_done
.Lscalar_beta_loop:
    movsd   (%rcx,%rax,8), %xmm3
    mulsd   %xmm1, %xmm3            # * beta
    movsd   %xmm3, (%rcx,%rax,8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_beta_loop
.Lbeta_done:

    # ---- Inner loop over k (0 .. nk-1) ------------------------
    testq   %r11, %r11
    jz      .Lk_done
    xorq    %rdx, %rdx              # k = 0

.Lk_loop:
    # s = alpha * A[i][k], broadcast to ymm2
    vmovsd  (%r8,%rdx,8), %xmm3     # load A[i][k]
    vmulsd  %xmm0, %xmm3, %xmm3     # xmm3 = alpha * A[i][k]  (keep in xmm3 for scalar part)
    vbroadcastsd %xmm3, %ymm2       # ymm2 = [s, s, s, s]

    # Vector part over columns (use ymm6, ymm7 as temporaries to preserve xmm3)
    xorq    %rax, %rax              # j = 0
    testq   %rbx, %rbx
    jz      .Lscalar_k

.Lvec_k:
    vmovupd (%rcx,%rax,8), %ymm6    # load C[i][j..j+3]
    vmovupd (%r10,%rax,8), %ymm7    # load B[k][j..j+3]
    vmulpd  %ymm2, %ymm7, %ymm7     # s * B[k][j..j+3]
    vaddpd  %ymm7, %ymm6, %ymm6     # C + s*B
    vmovupd %ymm6, (%rcx,%rax,8)    # store C
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec_k

.Lscalar_k:                         # scalar remainder (xmm3 still holds s)
    cmpq    %rsi, %rax
    jge     .Lscalar_k_done
.Lscalar_k_loop:
    movsd   (%rcx,%rax,8), %xmm4    # C[i][j]
    movsd   (%r10,%rax,8), %xmm6    # B[k][j]
    mulsd   %xmm3, %xmm6            # s * B[k][j]
    addsd   %xmm6, %xmm4            # C + s*B
    movsd   %xmm4, (%rcx,%rax,8)    # store C
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_k_loop
.Lscalar_k_done:

    # Advance B row pointer by 8*nj (row-major, next k)
    leaq    (%r10,%rsi,8), %r10

    # Next k
    incq    %rdx
    cmpq    %r11, %rdx
    jl      .Lk_loop

.Lk_done:
    # Advance C and A row pointers for next i
    leaq    (%rcx,%rsi,8), %rcx     # C += 8*nj
    leaq    (%r8,%r11,8), %r8       # A += 8*nk

    # Next row
    decq    %rdi
    jnz     .Lrow_loop

.Lend_rows:
    vzeroupper
    popq    %rbx
    ret
