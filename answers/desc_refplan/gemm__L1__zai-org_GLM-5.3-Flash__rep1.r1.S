# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
#
# System V ABI:
#   ni  -> rdi
#   nj  -> rsi
#   nk  -> rdx
#   C   -> rcx
#   A   -> r8
#   B   -> r9
#   alpha -> xmm0
#   beta  -> xmm1
#
# Row-major layout: element (i,j) of a c-column matrix is at i*c + j.
#
# C[i][j] <- beta * C[i][j], then for k = 0..nk-1:
#   C[i][j] += alpha * A[i][k] * B[k][j]
#
# Registers inside the loops:
#   rdi : remaining rows of C
#   rsi : nj (constant)
#   rdx : nk (constant)
#   rcx : current row of C      (advances by 8*nj per row)
#   r8  : current row of A      (advances by 8*nk per row)
#   r9  : base of B (kept)
#   r10 : row k of B            (advances by 8*nj per k)
#   r11 : k
#   rax : column index j
#   rbx : nj & -4  (end of the vectorized column part) - callee-saved
#   ymm5: beta broadcast
#   ymm2: alpha * A[i][k] broadcast
#   ymm3, ymm4: temporaries
#
# Note: all packed arithmetic uses the double-precision forms
# (vmulpd / vaddpd), since the data is double.

    .text
    .globl  gemm
    .type   gemm, @function

gemm:
    push    %rbx

    # rbx = nj & -4 (end of the 4-column vector part)
    mov     %rsi, %rbx
    and     $-4, %rbx

    # ymm5 = beta broadcast
    vbroadcastsd %xmm1, %ymm5

.Lrow_loop:                    # for each row i of C
    # ---- scale row of C by beta ----
    xor     %eax, %eax
.Lvp_scale:
    cmp     %rbx, %rax
    jae     .Lsp_scale
    vmovups (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovups %ymm3, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lvp_scale
.Lsp_scale:
    cmp     %rsi, %rax
    jae     .Lscale_done
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lsp_scale
.Lscale_done:

    # ---- accumulate alpha * A[i][k] * B[k][j] over k ----
    xor     %r11d, %r11d
    mov     %r9, %r10              # r10 = row k of B
.Lk_loop:
    cmp     %rdx, %r11             # k < nk ?
    jae     .Lk_done

    # s = alpha * A[i][k]; broadcast s
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # vector part over columns
    xor     %eax, %eax
.Lvp_alpha:
    cmp     %rbx, %rax
    jae     .Lsp_alpha
    vmovups (%r10,%rax,8), %ymm3     # B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3      # s * B[k][j..j+3]
    vmovups (%rcx,%rax,8), %ymm4     # C[i][j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lvp_alpha

    # scalar part: remaining columns
.Lsp_alpha:
    cmp     %rsi, %rax
    jae     .Lk_next
    vmovsd  (%r10,%rax,8), %xmm3     # B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm3      # s * B[k][j]
    vmovsd  (%rcx,%rax,8), %xmm4     # C[i][j]
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lsp_alpha

.Lk_next:
    lea     (%r10,%rsi,8), %r10      # advance to row k+1 of B
    inc     %r11
    jmp     .Lk_loop

.Lk_done:
    # advance C by one row (8*nj), A by one row (8*nk)
    lea     (%rcx,%rsi,8), %rcx
    lea     (%r8,%rdx,8), %r8
    dec     %rdi
    jnz     .Lrow_loop

    pop     %rbx
    vzeroupper
    ret

    .size   gemm, .-gemm
