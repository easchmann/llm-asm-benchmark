# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 ABI register mapping:
#   rdi  = ni
#   rsi  = nj
#   rdx  = nk
#   rcx  = alpha (passed in xmm3)
#   r8   = beta  (passed in xmm4)
#   r9   = C
#   [rsp+8] = A  (first stack arg)
#   [rsp+16] = B (second stack arg)

.text
.global gemm
.type   gemm,@function
.align  32

gemm:
    # ------------------------------------------------------------
    # Prologue – save callee-saved registers we will clobber
    # ------------------------------------------------------------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument shuffle – move incoming register args to
    # callee-saved registers so they survive the inner loops.
    # ------------------------------------------------------------
    movq    %rdi, %rbp          # ni
    movq    %rsi, %rbx          # nj
    movq    %rdx, %r12          # nk
    movq    %r9,  %r13          # C
    movq    8(%rsp),  %r14      # A  (saved by caller at [rsp+8] *after* return addr)
    movq    16(%rsp), %r15      # B  (at [rsp+16])

    vmovsd  %xmm3, %xmm5        # alpha  -> xmm5 (scalar)
    vmovsd  %xmm4, %xmm6        # beta   -> xmm6 (scalar)

    vbroadcastsd  %xmm5, %ymm5  # ymm5 = [alpha,alpha,alpha,alpha]
    vbroadcastsd  %xmm6, %ymm6  # ymm6 = [beta, beta,  beta,  beta ]

    # ------------------------------------------------------------
    # Outer loop over i (rows of A / C)
    # ------------------------------------------------------------
    xorq    %rdi, %rdi          # i = 0
.L_i_loop:
    cmpq    %rbp, %rdi
    jge     .L_all_done

    # Scale C[i][:] by beta
    # C_row = C + i*nj
    movq    %rdi, %rax
    imulq   %rbx, %rax          # rax = i * nj
    leaq    (%r13,%rax,8), %rcx # rcx = &C[i][0]

    xorq    %rsi, %rsi          # j = 0
.L_beta_vec:
    leaq    32(%rsi), %rax
    cmpq    %rbx, %rax
    ja      .L_beta_scalar

    vmovupd (%rcx,%rsi,8), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $4, %rsi
    jmp     .L_beta_vec
.L_beta_scalar:
    cmpq    %rbx, %rsi
    jge     .L_beta_done
    vmovsd  (%rcx,%rsi,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rsi,8)
    incq    %rsi
    jmp     .L_beta_scalar
.L_beta_done:

    # A_row = A + i*nk
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %rdx # rdx = &A[i][0]

    # k-loop
    xorq    %r8, %r8            # k = 0
.L_k_loop:
    cmpq    %r12, %r8
    jge     .L_k_done

    # load A[i][k] and multiply by alpha
    vmovsd  (%rdx,%r8,8), %xmm7
    vbroadcastsd %xmm7, %ymm7
    vmulpd  %ymm5, %ymm7, %ymm7     # ymm7 = alpha * A[i][k]

    # B_row = B + k*nj
    movq    %r8, %rax
    imulq   %rbx, %rax
    leaq    (%r15,%rax,8), %r9      # r9 = &B[k][0]

    # j-loop vectorised
    xorq    %rsi, %rsi              # j = 0
.L_j_vec:
    leaq    32(%rsi), %rax
    cmpq    %rbx, %rax
    ja      .L_j_scalar

    vmovupd (%r9,%rsi,8), %ymm0     # B[k][j:j+4]
    vfmadd231pd %ymm7, %ymm0, (%rcx,%rsi,8)  # C[i][j:j+4] += ymm7 * ymm0
    addq    $4, %rsi
    jmp     .L_j_vec
.L_j_scalar:
    cmpq    %rbx, %rsi
    jge     .L_j_done
    vmovsd  (%r9,%rsi,8), %xmm1     # load B[k][j] into xmm1
    vfmadd231sd %xmm7, %xmm1, (%rcx,%rsi,8)  # C[i][j] += xmm7 * xmm1
    incq    %rsi
    jmp     .L_j_scalar
.L_j_done:

    incq    %r8
    jmp     .L_k_loop
.L_k_done:

    incq    %rdi
    jmp     .L_i_loop
.L_all_done:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
