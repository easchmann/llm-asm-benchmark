# ---------------------------------------------------------------------------
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D);
#
# System V AMD64:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   8(%rsp_entry) = B, 16(%rsp_entry) = C, 24(%rsp_entry) = D
#   (=> 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D after the prologue)
#
# Layout (row major):
#   A   : ni x nk       B : nk x nj
#   tmp : ni x nj       C : nj x nl      D : ni x nl
#
# tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
# D[i][j]   = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
#
# The inner k-reduction is done in strictly increasing k order with a
# single accumulator per output element, so the results match a naive
# scalar reference bit for bit.  No AVX-512, no FMA, no function calls.
# ---------------------------------------------------------------------------

    .text
    .p2align 4
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12              # r12 = ni
    movq    %rsi, %r13              # r13 = nj
    movq    %rdx, %r14              # r14 = nk
    movq    %rcx, %r15              # r15 = nl
    movq    %r8,  %rbx              # rbx  = tmp base

    vbroadcastsd %xmm0, %ymm13      # ymm13 = alpha x 4
    vbroadcastsd %xmm1, %ymm12      # ymm12 = beta  x 4

# ======================= phase 1: tmp = alpha * (A*B) =======================
# rdi  = i counter          r10 = A row pointer (walks over i)
# rsi  = tmp row pointer    r8  = B column-block pointer (walks within row)
# r9   = tmp write pointer  r11 = B[k][j] pointer (walks within k)
# rdx  = A[i][k] pointer    rcx = k counter     rax = 8-column block counter

    movq    %r12, %rdi              # i = ni
    movq    %r9,  %r10              # A  row pointer
    movq    %rbx, %rsi              # tmp row pointer

.Lp1_i:
    movq    16(%rbp), %r8           # B block pointer = B base
    movq    %rsi, %r9               # tmp write pointer = tmp row
    movq    %r13, %rax
    shrq    $3, %rax                # number of 8-wide column blocks
    testq   %rax, %rax
    jz      .Lp1_tail

    .p2align 4
.Lp1_j:
    vxorpd  %ymm3, %ymm3, %ymm3    # acc for j .. j+3
    vxorpd  %ymm4, %ymm4, %ymm4    # acc for j+4 .. j+7
    movq    %r10, %rdx              # A[i][0]
    movq    %r8,  %r11              # B[0][j0]
    movq    %r14, %rcx              # k = nk

    .p2align 4
.Lp1_k:
    vbroadcastsd (%rdx), %ymm5     # ymm5 = A[i][k] x 4
    vmovupd  (%r11), %ymm6
    vmulpd   %ymm5, %ymm6, %ymm6
    vaddpd   %ymm6, %ymm3, %ymm3
    vmovupd  32(%r11), %ymm6
    vmulpd   %ymm5, %ymm6, %ymm6
    vaddpd   %ymm6, %ymm4, %ymm4
    addq    $8, %rdx                # A[i][k+1]
    leaq    (%r11, %r13, 8), %r11   # B[k+1][j0]  (row stride = nj)
    decq    %rcx
    jnz     .Lp1_k

    vmulpd   %ymm13, %ymm3, %ymm3   # alpha * sum
    vmulpd   %ymm13, %ymm4, %ymm4
    vmovupd  %ymm3, (%r9)
    vmovupd  %ymm4, 32(%r9)
    addq    $64, %r9
    addq    $64, %r8
    decq    %rax
    jnz     .Lp1_j

.Lp1_tail:                          # nj % 8 remaining columns (scalar)
    movq    %r13, %rcx
    andq    $7, %rcx
    jz      .Lp1_next

    .p2align 4
.Lp1_tcol:
    vxorpd  %xmm6, %xmm6, %xmm6    # sum = 0
    movq    %r10, %rdx              # A[i][0]
    movq    %r8,  %r11              # B[0][j]
    movq    %r14, %rax              # k = nk

    .p2align 4
.Lp1_tk:
    vmovsd  (%rdx), %xmm7           # A[i][k]
    vmulsd  (%r11), %xmm7, %xmm8    # A[i][k] * B[k][j]
    vaddsd  %xmm8, %xmm6, %xmm6
    addq    $8, %rdx
    leaq    (%r11, %r13, 8), %r11
    decq    %rax
    jnz     .Lp1_tk

    vmulsd  %xmm0, %xmm6, %xmm6     # alpha * sum
    vmovsd  %xmm6, (%r9)
    addq    $8, %r9
    addq    $8, %r8
    decq    %rcx
    jnz     .Lp1_tcol

.Lp1_next:
    leaq    (%rsi, %r13, 8), %rsi   # next tmp row
    leaq    (%r10, %r14, 8), %r10   # next A row
    decq    %rdi
    jnz     .Lp1_i

# ====================== phase 2: D = beta*D + tmp*C ========================
# rbx  = tmp row pointer (walks over i, also reset per column block)
# rsi  = tmp[i][k] pointer (walks within k)
# r8   = C column-block pointer (walks within row)
# r9   = D write pointer       r10 = D row pointer (walks over i)
# r11  = C[k][j] pointer       rcx = k counter      rax = block counter

    movq    %r12, %rdi              # i = ni
    movq    32(%rbp), %r10          # D row pointer

.Lp2_i:
    movq    24(%rbp), %r8           # C block pointer = C base
    movq    %r10, %r9               # D write pointer = D row
    movq    %r15, %rax
    shrq    $3, %rax                # number of 8-wide column blocks
    testq   %rax, %rax
    jz      .Lp2_tail

    .p2align 4
.Lp2_j:
    vxorpd  %ymm3, %ymm3, %ymm3    # acc for j .. j+3
    vxorpd  %ymm4, %ymm4, %ymm4    # acc for j+4 .. j+7
    movq    %rbx, %rsi              # tmp[i][0]
    movq    %r8,  %r11              # C[0][j0]
    movq    %r13, %rcx              # k = nj

    .p2align 4
.Lp2_k:
    vbroadcastsd (%rsi), %ymm5     # ymm5 = tmp[i][k] x 4
    vmovupd  (%r11), %ymm6
    vmulpd   %ymm5, %ymm6, %ymm6
    vaddpd   %ymm6, %ymm3, %ymm3
    vmovupd  32(%r11), %ymm6
    vmulpd   %ymm5, %ymm6, %ymm6
    vaddpd   %ymm6, %ymm4, %ymm4
    addq    $8, %rsi                # tmp[i][k+1] (contiguous)
    leaq    (%r11, %r15, 8), %r11   # C[k+1][j0]  (row stride = nl)
    decq    %rcx
    jnz     .Lp2_k

    vmovupd  (%r9), %ymm6           # D[i][j .. j+3]
    vmulpd   %ymm12, %ymm6, %ymm6   # beta * D
    vaddpd   %ymm6, %ymm3, %ymm3    # beta*D + sum
    vmovupd  32(%r9), %ymm6
    vmulpd   %ymm12, %ymm6, %ymm6
    vaddpd   %ymm6, %ymm4, %ymm4
    vmovupd  %ymm3, (%r9)
    vmovupd  %ymm4, 32(%r9)
    addq    $64, %r9
    addq    $64, %r8
    decq    %rax
    jnz     .Lp2_j

.Lp2_tail:                          # nl % 8 remaining columns (scalar)
    movq    %r15, %rcx
    andq    $7, %rcx
    jz      .Lp2_next

    .p2align 4
.Lp2_tcol:
    vxorpd  %xmm6, %xmm6, %xmm6    # sum = 0
    movq    %rbx, %rsi              # tmp[i][0]
    movq    %r8,  %r11              # C[0][j]
    movq    %r13, %rax              # k = nj

    .p2align 4
.Lp2_tk:
    vmovsd  (%rsi), %xmm7           # tmp[i][k]
    vmulsd  (%r11), %xmm7, %xmm8    # tmp[i][k] * C[k][j]
    vaddsd  %xmm8, %xmm6, %xmm6
    addq    $8, %rsi
    leaq    (%r11, %r15, 8), %r11
    decq    %rax
    jnz     .Lp2_tk

    vmovsd  (%r9), %xmm7            # D[i][j]
    vmulsd  %xmm1, %xmm7, %xmm7     # beta * D
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r9)
    addq    $8, %r9
    addq    $8, %r8
    decq    %rcx
    jnz     .Lp2_tcol

.Lp2_next:
    leaq    (%rbx, %r13, 8), %rbx   # next tmp row
    leaq    (%r10, %r15, 8), %r10   # next D row
    decq    %rdi
    jnz     .Lp2_i

    # ---- epilogue ----
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
