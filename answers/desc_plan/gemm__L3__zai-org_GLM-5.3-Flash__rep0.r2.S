# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C = alpha * A * B + beta * C, row-major, all sizes >= 1.
#
# System V AMD64:
#   rdi = ni      rsi = nj     rdx = nk
#   xmm0 = alpha  xmm1 = beta
#   rcx = C       r8 = A       r9 = B
#
# Fixes vs previous attempt: the vector loops must NOT use ymm0/ymm1,
# because their low 128 bits are xmm0/xmm1, which hold alpha and beta.
# Here the vector temporaries are ymm4/ymm5 and the scalar temp is xmm6.

    .text
    .p2align 4
    .globl gemm
    .type   gemm, @function
gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # 8-byte scratch slot for broadcasts

    # rbx = &A[i][k]   (walks +8 per k; nk steps land exactly on A[i+1][0])
    # rbp = &C[i][0]   (advance 8*nj bytes per row i)
    # r12 = i counter, r13 = &B[k][0], r14 = nj & ~3, r15 = k counter
    # rax = column index j, rsi = nj, rdx = nk, rdi = B base
    # xmm0 = alpha, xmm1 = beta, xmm2 = alpha*A[i][k]
    # ymm2 = alpha*A[i][k] broadcast, ymm3 = beta broadcast
    # ymm4/ymm5 = vector temps (never touch xmm0/xmm1!), xmm6 = scalar temp
    mov     %rdi, %r12
    mov     %rsi, %r14
    and     $-4, %r14               # r14 = nj - (nj % 4) (full 4-vectors)
    mov     %r9, %rdi               # rdi = B base pointer
    mov     %r8, %rbx               # rbx = A base pointer
    mov     %rcx, %rbp              # rbp = C base pointer

    vmovsd  %xmm1, (%rsp)
    vbroadcastsd (%rsp), %ymm3      # ymm3 = beta in all four lanes (fixed)

.Louter:                            # ---- loop over rows i ----
    mov     %rdx, %r15              # r15 = nk
    mov     %rdi, %r13              # r13 = B (start of row k = 0)

    # ---- pass 1: scale row i of C by beta ----
    xor     %eax, %eax
.Lbetavec:
    cmp     %r14, %rax
    jae     .Lbetatail
    vmovupd (%rbp,%rax,8), %ymm4    # C[i][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4     # *= beta
    vmovupd %ymm4, (%rbp,%rax,8)
    add     $4, %rax
    jmp     .Lbetavec
.Lbetatail:
    cmp     %rsi, %rax              # remaining nj % 4 columns
    jae     .Lbetasetup
    vmovsd  (%rbp,%rax,8), %xmm6    # C[i][j]
    vmulsd  %xmm1, %xmm6, %xmm6     # *= beta
    vmovsd  %xmm6, (%rbp,%rax,8)
    inc     %rax
    jmp     .Lbetatail

.Lbetasetup:
    # ---- pass 2: accumulate alpha*A[i][k]*B[k][j] over k ----
.Lkloop:
    vmovsd  (%rbx), %xmm2           # A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2     # *= alpha
    vmovsd  %xmm2, (%rsp)
    vbroadcastsd (%rsp), %ymm2      # ymm2 = alpha*A[i][k] in all lanes
                                    # (low lane of ymm2 == xmm2, unchanged)

    xor     %eax, %eax              # restart column index for this k
.Ljvec:
    cmp     %r14, %rax
    jae     .Ljtail
    vmovupd (%rbp,%rax,8), %ymm4    # C[i][j..j+3]
    vmovupd (%r13,%rax,8), %ymm5    # B[k][j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm5     # alpha*A[i][k] * B[k][j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4     #
    vmovupd %ymm4, (%rbp,%rax,8)
    add     $4, %rax
    jmp     .Ljvec
.Ljtail:
    cmp     %rsi, %rax
    jae     .Lkdnext
    vmovsd  (%r13,%rax,8), %xmm6    # B[k][j]
    vmulsd  %xmm2, %xmm6, %xmm6     # * alpha*A[i][k]
    vaddsd  (%rbp,%rax,8), %xmm6, %xmm6   # += C[i][j]
    vmovsd  %xmm6, (%rbp,%rax,8)
    inc     %rax
    jmp     .Ljtail

.Lkdnext:
    add     $8, %rbx                # next A[i][k]
    lea     (%r13,%rsi,8), %r13     # next row of B (stride 8*nj bytes)
    dec     %r15
    jnz     .Lkloop

    lea     (%rbp,%rsi,8), %rbp     # next row of C (stride 8*nj bytes)
    dec     %r12
    jnz     .Louter

    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gemm, .-gemm
