# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C = alpha*A*B + beta*C
# Row-major layouts: A is ni x nk, B is nk x nj, C is ni x nj.

    .text
    .align 16
    .globl gemm
    .type gemm, @function
gemm:
    push    %rbx                            # callee-saved

# Register assignment (System V):
#   ni -> rdi (counter of rows of C), nj -> rsi, nk -> rdx,
#   C -> rcx (current row of C), A -> r8 (current row of A), B -> r9
#   rbx = nj & -4 (end of the 4-wide vector part over columns)
#   ymm0 = 4 x alpha, ymm1 = 4 x beta (low lane still holds the scalar
#   alpha/beta for the scalar tails), ymm2 = broadcast of alpha*A[i][k],
#   ymm3/ymm4 = temporaries, r10 = row k of B, r11 = k, rax = column j.

    mov     %rsi, %rbx
    and     $-4, %rbx                       # rbx = nj & ~3

    vbroadcastsd %xmm0, %ymm0               # ymm0 = 4 x alpha (AVX2 reg form)
    vbroadcastsd %xmm1, %ymm1               # ymm1 = 4 x beta

.Lrow:                                      # for each row i of C (rdi > 0)
    # ---- C[i][j] *= beta ----
    xor     %eax, %eax
    test    %rbx, %rbx
    jz      .Lscale_scalar
.Lscale_vec:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %rbx, %rax
    jb      .Lscale_vec
.Lscale_scalar:
    mov     %rbx, %rax                      # j = nj & ~3
    cmp     %rsi, %rax
    jae     .Lscale_done
    movsd   (%rcx,%rax,8), %xmm3
    mulsd   %xmm1, %xmm3                    # xmm1 low lane = beta
    movsd   %xmm3, (%rcx,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lscale_scalar
.Lscale_done:

    # ---- C[i][j] += alpha * A[i][k] * B[k][j] for all k ----
    mov     %r9, %r10                       # r10 = B + k*nj, starts at B
    xor     %r11d, %r11d                    # k = 0
.Lk:
    vbroadcastsd (%r8,%r11,8), %ymm2        # 4 x A[i][k] (AVX1 memory form)
    vmulpd  %ymm0, %ymm2, %ymm2             # ymm2 = 4 x (alpha * A[i][k])

    # vector part: j = 0 .. (nj & ~3) - 1 step 4
    xor     %eax, %eax
    test    %rbx, %rbx
    jz      .Lj_scalar
.Lj_vec:
    vmulpd  (%r10,%rax,8), %ymm2, %ymm4     # ymm4 = s * B[k][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm3            # ymm3 = C[i][j..j+3]
    vaddpd  %ymm4, %ymm3, %ymm3             # ymm3 += s * B[k][j..j+3]
    vmovupd %ymm3, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %rbx, %rax
    jb      .Lj_vec
.Lj_scalar:
    # scalar part: remaining 0..3 columns
    mov     %rbx, %rax
    cmp     %rsi, %rax
    jae     .Lk_next
.Lj_scal_loop:
    movsd   (%r10,%rax,8), %xmm4            # B[k][j]
    mulsd   %xmm2, %xmm4                    # xmm2 low lane = alpha*A[i][k]
    movsd   (%rcx,%rax,8), %xmm3            # C[i][j]
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lj_scal_loop
.Lk_next:
    lea     (%r10,%rsi,8), %r10             # advance to row k+1 of B
    inc     %r11
    cmp     %rdx, %r11
    jb      .Lk

    # ---- next row of C / A ----
    lea     (%rcx,%rsi,8), %rcx             # advance C row by 8*nj
    lea     (%r8,%rdx,8), %r8               # advance A row by 8*nk
    dec     %rdi
    jnz     .Lrow

    pop     %rbx
    vzeroupper
    ret
