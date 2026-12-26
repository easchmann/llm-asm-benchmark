    .text
    .globl  gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
#   rdi = ni           (kept as remaining-row counter)
#   rsi = nj           (column count, kept)
#   rdx = nk           (inner dimension, kept)
#   xmm0 = alpha       (kept)
#   xmm1 = beta        (kept)
#   rcx = C            (advanced by 8*nj per row)
#   r8  = A            (advanced by 8*nk per row)
#   r9  = B            (kept)
#
#   rbx = nj & -4      (end of the 4-wide vector part)
#   rax = j            (column index)
#   r10 = &B[k][0]     (advanced by 8*nj per k)
#   r11 = k
#   ymm5 = beta broadcast to 4 lanes
#   xmm2 = alpha*A[i][k] scalar, ymm2 = broadcast of it

gemm:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = nj rounded down to a multiple of 4
    vbroadcastsd %xmm1, %ymm5       # ymm5 = {beta, beta, beta, beta}

.row_loop:                          # rdi >= 1 rows remain
    # --- scale C[i][:] by beta ---
    xorq    %rax, %rax              # j = 0
    testq   %rbx, %rbx
    jz      .scale_scalar_entry
.scale_vec:                         # j < rbx, four columns at a time
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .scale_vec
.scale_scalar_entry:
    cmpq    %rsi, %rax
    jae     .scale_done
.scale_scalar:                      # remaining columns j < nj
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jb      .scale_scalar
.scale_done:

    # --- for k = 0..nk-1: C[i][:] += alpha*A[i][k] * B[k][:] ---
    movq    %r9, %r10               # r10 = &B[0][0]
    xorq    %r11, %r11              # k = 0
.k_loop:                            # rdx >= 1, loop is always entered
    vmovsd  (%r8,%r11,8), %xmm2     # A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2     # s = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2       # ymm2 = {s, s, s, s}  (xmm2 keeps s)

    xorq    %rax, %rax              # j = 0
    testq   %rbx, %rbx
    jz      .update_scalar_entry
.update_vec:                        # j < rbx, four columns at a time
    vmovupd (%r10,%rax,8), %ymm3    # B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3     # s * B[k][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm4    # C[i][j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .update_vec
.update_scalar_entry:
    cmpq    %rsi, %rax
    jae     .update_done
.update_scalar:                     # remaining columns j < nj
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rcx,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jb      .update_scalar
.update_done:
    leaq    (%r10,%rsi,8), %r10     # r10 = &B[k+1][0]
    addq    $1, %r11
    cmpq    %rdx, %r11
    jb      .k_loop

    leaq    (%rcx,%rsi,8), %rcx     # next row of C (8*nj bytes ahead)
    leaq    (%r8,%rdx,8), %r8       # next row of A (8*nk bytes ahead)
    subq    $1, %rdi
    jnz     .row_loop

    vzeroupper
    popq    %rbx
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
