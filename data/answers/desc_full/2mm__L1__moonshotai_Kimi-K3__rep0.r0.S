    .text
    .globl  mm2
    .type   mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# SysV AMD64:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: B = 8(%rsp), C = 16(%rsp), D = 24(%rsp) at entry

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    movq    104(%rsp), %rbx         # B
    movq    112(%rsp), %rbp         # C
    movq    120(%rsp), %r12         # D

    vbroadcastsd %xmm0, %ymm14      # alpha in all lanes
    vbroadcastsd %xmm1, %ymm15      # beta in all lanes

    # precompute limits / strides
    movq    %rsi, %rax
    andq    $-16, %rax
    movq    %rax, 0(%rsp)           # nj rounded down to multiple of 16
    movq    %rsi, %rax
    andq    $-4, %rax
    movq    %rax, 8(%rsp)           # nj rounded down to multiple of 4
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, 16(%rsp)          # nj * 8 (row stride of tmp/B)
    movq    %rcx, %rax
    andq    $-16, %rax
    movq    %rax, 24(%rsp)          # nl rounded down to multiple of 16
    movq    %rcx, %rax
    andq    $-4, %rax
    movq    %rax, 32(%rsp)          # nl rounded down to multiple of 4
    movq    %rcx, %rax
    shlq    $3, %rax
    movq    %rax, 40(%rsp)          # nl * 8 (row stride of C/D)

# ----------------------------------------------------------------------
# first product: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# ----------------------------------------------------------------------
    xorq    %r10, %r10              # i = 0
.L1_i:
    cmpq    %rdi, %r10
    jae     .L1_idone

    movq    %r10, %r13
    imulq   %rsi, %r13
    leaq    (%r8,%r13,8), %r13      # r13 = &tmp[i][0]

    movq    %r10, %r14
    imulq   %rdx, %r14
    leaq    (%r9,%r14,8), %r14      # r14 = &A[i][0]

    # zero tmp row i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r11, %r11              # j = 0
.L1_z4:
    cmpq    8(%rsp), %r11
    jae     .L1_ztcheck
    vmovupd %ymm0, (%r13,%r11,8)
    addq    $4, %r11
    jmp     .L1_z4
.L1_ztcheck:
    cmpq    %rsi, %r11
    jae     .L1_zdone
.L1_zt:
    vmovsd  %xmm0, (%r13,%r11,8)
    incq    %r11
    cmpq    %rsi, %r11
    jb      .L1_zt
.L1_zdone:

    xorq    %rax, %rax              # k = 0
.L1_k:
    vbroadcastsd (%r14,%rax,8), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1    # ymm1 = alpha * A[i][k] (x4)

    movq    %rax, %r15
    imulq   16(%rsp), %r15
    addq    %rbx, %r15              # r15 = &B[k][0]

    xorq    %r11, %r11              # j = 0
.L1_j16:
    cmpq    0(%rsp), %r11
    jae     .L1_j4check
    vmovupd (%r13,%r11,8), %ymm3
    vmovupd 32(%r13,%r11,8), %ymm4
    vmovupd 64(%r13,%r11,8), %ymm5
    vmovupd 96(%r13,%r11,8), %ymm6
    vfmadd231pd (%r15,%r11,8), %ymm1, %ymm3
    vfmadd231pd 32(%r15,%r11,8), %ymm1, %ymm4
    vfmadd231pd 64(%r15,%r11,8), %ymm1, %ymm5
    vfmadd231pd 96(%r15,%r11,8), %ymm1, %ymm6
    vmovupd %ymm3, (%r13,%r11,8)
    vmovupd %ymm4, 32(%r13,%r11,8)
    vmovupd %ymm5, 64(%r13,%r11,8)
    vmovupd %ymm6, 96(%r13,%r11,8)
    addq    $16, %r11
    jmp     .L1_j16
.L1_j4check:
    cmpq    8(%rsp), %r11
    jae     .L1_jtcheck
.L1_j4:
    vmovupd (%r13,%r11,8), %ymm3
    vfmadd231pd (%r15,%r11,8), %ymm1, %ymm3
    vmovupd %ymm3, (%r13,%r11,8)
    addq    $4, %r11
    cmpq    8(%rsp), %r11
    jb      .L1_j4
.L1_jtcheck:
    cmpq    %rsi, %r11
    jae     .L1_knext
.L1_jt:
    vmovsd  (%r15,%r11,8), %xmm2
    vmovsd  (%r13,%r11,8), %xmm3
    vfmadd231sd %xmm2, %xmm1, %xmm3
    vmovsd  %xmm3, (%r13,%r11,8)
    incq    %r11
    cmpq    %rsi, %r11
    jb      .L1_jt
.L1_knext:
    incq    %rax
    cmpq    %rdx, %rax              # k < nk
    jb      .L1_k

    incq    %r10
    jmp     .L1_i
.L1_idone:

# ----------------------------------------------------------------------
# second product: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
# ----------------------------------------------------------------------
    xorq    %r10, %r10              # i = 0
.L2_i:
    cmpq    %rdi, %r10
    jae     .L2_idone

    movq    %r10, %r13
    imulq   %rsi, %r13
    leaq    (%r8,%r13,8), %r13      # r13 = &tmp[i][0]

    movq    %r10, %r14
    imulq   %rcx, %r14
    leaq    (%r12,%r14,8), %r14     # r14 = &D[i][0]

    # D row *= beta
    xorq    %r11, %r11              # j = 0
.L2_s4:
    cmpq    32(%rsp), %r11
    jae     .L2_stcheck
    vmovupd (%r14,%r11,8), %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%r11,8)
    addq    $4, %r11
    jmp     .L2_s4
.L2_stcheck:
    cmpq    %rcx, %r11
    jae     .L2_sdiff
.L2_st:
    vmovsd  (%r14,%r11,8), %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%r11,8)
    incq    %r11
    cmpq    %rcx, %r11
    jb      .L2_st
.L2_sdiff:

    xorq    %rax, %rax              # k = 0
.L2_k:
    vbroadcastsd (%r13,%rax,8), %ymm1   # ymm1 = tmp[i][k] (x4)

    movq    %rax, %r15
    imulq   40(%rsp), %r15
    addq    %rbp, %r15              # r15 = &C[k][0]

    xorq    %r11, %r11              # j = 0
.L2_j16:
    cmpq    24(%rsp), %r11
    jae     .L2_j4check
    vmovupd (%r14,%r11,8), %ymm3
    vmovupd 32(%r14,%r11,8), %ymm4
    vmovupd 64(%r14,%r11,8), %ymm5
    vmovupd 96(%r14,%r11,8), %ymm6
    vfmadd231pd (%r15,%r11,8), %ymm1, %ymm3
    vfmadd231pd 32(%r15,%r11,8), %ymm1, %ymm4
    vfmadd231pd 64(%r15,%r11,8), %ymm1, %ymm5
    vfmadd231pd 96(%r15,%r11,8), %ymm1, %ymm6
    vmovupd %ymm3, (%r14,%r11,8)
    vmovupd %ymm4, 32(%r14,%r11,8)
    vmovupd %ymm5, 64(%r14,%r11,8)
    vmovupd %ymm6, 96(%r14,%r11,8)
    addq    $16, %r11
    jmp     .L2_j16
.L2_j4check:
    cmpq    32(%rsp), %r11
    jae     .L2_jtcheck
.L2_j4:
    vmovupd (%r14,%r11,8), %ymm3
    vfmadd231pd (%r15,%r11,8), %ymm1, %ymm3
    vmovupd %ymm3, (%r14,%r11,8)
    addq    $4, %r11
    cmpq    32(%rsp), %r11
    jb      .L2_j4
.L2_jtcheck:
    cmpq    %rcx, %r11
    jae     .L2_knext
.L2_jt:
    vmovsd  (%r15,%r11,8), %xmm2
    vmovsd  (%r14,%r11,8), %xmm3
    vfmadd231sd %xmm2, %xmm1, %xmm3
    vmovsd  %xmm3, (%r14,%r11,8)
    incq    %r11
    cmpq    %rcx, %r11
    jb      .L2_jt
.L2_knext:
    incq    %rax
    cmpq    %rsi, %rax              # k < nj
    jb      .L2_k

    incq    %r10
    jmp     .L2_i
.L2_idone:

    vzeroupper
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
