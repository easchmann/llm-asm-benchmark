    .text
    .globl  gemm
    .type   gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Computes C = alpha*A*B + beta*C (all row-major).
# Strategy: scale row C[i][:] by beta, then for each k add
# (alpha*A[i][k]) * B[k][:] into C[i][:], vectorized 4 doubles at
# a time over the column index j (AVX/AVX2), with a scalar tail.
gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = i counter (ni)
    movq    %rsi, %r13              # r13 = nj
    movq    %rdx, %r14              # r14 = nk
    movq    %rcx, %r15              # r15 = &C[i][0]
    movq    %r8,  %rbp              # rbp = &A[i][0]
    movq    %r9,  %rbx              # rbx = B base

    vbroadcastsd %xmm0, %ymm4       # ymm4 = {alpha,alpha,alpha,alpha}
    vbroadcastsd %xmm1, %ymm5       # ymm5 = {beta, beta, beta, beta}

    movq    %r13, %r8
    andq    $-4, %r8                # r8 = nj rounded down to multiple of 4

.Li_loop:
    testq   %r12, %r12
    jz      .Ldone

    # ---- C[i][:] = beta * C[i][:] ----
    xorq    %r10, %r10              # j = 0
.Lscale4:
    cmpq    %r8, %r10
    jae     .Lscale1
    vmovupd (%r15,%r10,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%r10,8)
    addq    $4, %r10
    jmp     .Lscale4
.Lscale1:
    cmpq    %r13, %r10
    jae     .Lkstart
    vmovsd  (%r15,%r10,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r10,8)
    incq    %r10
    jmp     .Lscale1

    # ---- for k: C[i][:] += (alpha*A[i][k]) * B[k][:] ----
.Lkstart:
    xorq    %r11, %r11              # k = 0
    movq    %rbx, %rax              # rax = &B[k][0] (row 0)
.Lk_loop:
    cmpq    %r14, %r11
    jae     .Lnext_i

    vbroadcastsd (%rbp,%r11,8), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0     # ymm0 = alpha*A[i][k] in all lanes

    xorq    %r10, %r10              # j = 0
.Lk_vec:
    cmpq    %r8, %r10
    jae     .Lk_rem
    vmovupd (%rax,%r10,8), %ymm1    # B[k][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r15,%r10,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r15,%r10,8)
    addq    $4, %r10
    jmp     .Lk_vec
.Lk_rem:
    cmpq    %r13, %r10
    jae     .Lnext_k
    vmovsd  (%rax,%r10,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1     # xmm0 low lane = alpha*A[i][k]
    vaddsd  (%r15,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%r10,8)
    incq    %r10
    jmp     .Lk_rem
.Lnext_k:
    leaq    (%rax,%r13,8), %rax     # advance B to next row (stride nj)
    incq    %r11
    jmp     .Lk_loop

.Lnext_i:
    leaq    (%rbp,%r14,8), %rbp     # advance A to next row (stride nk)
    leaq    (%r15,%r13,8), %r15     # advance C to next row (stride nj)
    decq    %r12
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
