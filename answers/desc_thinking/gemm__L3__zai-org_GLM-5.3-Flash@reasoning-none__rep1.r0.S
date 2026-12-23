/*
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * C(i,j) = alpha * sum_k A(i,k)*B(k,j) + beta * C(i,j)
 *
 * Row-major, doubles.  System V AMD64: %rdi=ni %rsi=nj %rdx=nk,
 * %xmm0=alpha, %xmm1=beta, %rcx=C, %r8=A, %r9=B.
 * Uses only AVX1/AVX2/VEX instructions (no FMA, no AVX-512).
 */
    .text
    .globl  gemm
    .p2align 5
    .type   gemm, @function
gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp               # keeps %rsp 16-byte aligned

    movq    %rdi, %rbx              # rbx = ni (row counter)
    movq    %rdx, %r12              # r12 = nk (k-loop count)

    movq    %rsi, %r15
    shrq    $3, %r15                # r15 = nj / 8  (full 8-column groups)
    movq    %rsi, %r13
    andq    $7, %r13                # r13 = nj % 8  (remaining columns)

    shlq    $3, %rdx                # rdx = 8*nk  (row stride of A)
    shlq    $3, %rsi                # rsi = 8*nj  (row stride of B and C)

    # broadcast alpha and beta into all lanes
    vmovsd  %xmm0, (%rsp)
    vmovsd  %xmm1, 8(%rsp)
    vbroadcastsd (%rsp), %ymm15     # ymm15 = alpha
    vbroadcastsd 8(%rsp), %ymm14    # ymm14 = beta

.Lrow_loop:                         # for each row i of A / C
    movq    %r9,  %rdi              # rdi: column cursor in B
    movq    %rcx, %rbp              # rbp: column cursor in this row of C
    movq    %r15, %r14              # 8-column group counter
    testq   %r15, %r15
    je      .Lrem4

    # ---- 8 columns per iteration: two 4-wide dot products sharing A ----
    .p2align 4
.Lpair_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # acc0 = 0
    vxorpd  %ymm3, %ymm3, %ymm3     # acc1 = 0
    movq    %r8,  %rax              # rax -> A[i][0]
    movq    %rdi, %r11              # r11 -> B[k][c]
    movq    %r12, %r10              # r10 = nk
.Lk_loop:
    vbroadcastsd (%rax), %ymm1      # A[i][k] in every lane
    vmovupd (%r11), %ymm2           # B[k][c .. c+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # A[i][k] * B[k][c..c+3]
    vaddpd  %ymm2, %ymm0, %ymm0     # acc0 += ...
    vmovupd 32(%r11), %ymm2         # B[k][c+4 .. c+7]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3     # acc1 += ...
    addq    $8, %rax                # next element of row A[i][]
    addq    %rsi, %r11              # next row of B
    decq    %r10
    jne     .Lk_loop

    vmulpd  %ymm15, %ymm0, %ymm1    # alpha * acc0
    vmovupd (%rbp), %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2    # beta * C
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp)           # C[c .. c+3]   = alpha*acc0 + beta*C
    vmulpd  %ymm15, %ymm3, %ymm1    # alpha * acc1
    vmovupd 32(%rbp), %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 32(%rbp)         # C[c+4 .. c+7] = alpha*acc1 + beta*C

    addq    $64, %rdi
    addq    $64, %rbp
    decq    %r14
    jne     .Lpair_loop

.Lrem4:
    testq   %r13, %r13
    je      .Lrow_done
    cmpq    $4, %r13
    jb      .Lscalar_setup

    # ---- one 4-wide dot product for the next 4 leftover columns ----
    .p2align 4
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r8,  %rax
    movq    %rdi, %r11
    movq    %r12, %r10
.Lk4_loop:
    vbroadcastsd (%rax), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $8, %rax
    addq    %rsi, %r11
    decq    %r10
    jne     .Lk4_loop

    vmulpd  %ymm15, %ymm0, %ymm1
    vmovupd (%rbp), %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp)
    addq    $32, %rdi
    addq    $32, %rbp
    leaq    -4(%r13), %r14          # columns still left after this chunk
    jmp     .Lscalar_test

.Lscalar_setup:
    movq    %r13, %r14
.Lscalar_test:
    testq   %r14, %r14
    je      .Lrow_done

    # ---- at most 3 remaining columns, plain scalar ----
    .p2align 4
.Lscalar_loop:
    vxorpd  %xmm0, %xmm0, %xmm0     # acc = 0
    movq    %r8,  %rax              # rax -> A[i][0]
    movq    %rdi, %r11              # r11 -> B[k][j]
    movq    %r12, %r10              # r10 = nk
.Lsk_loop:
    vmovsd  (%r11), %xmm1           # B[k][j]
    vmulsd  (%rax), %xmm1, %xmm1    # A[i][k] * B[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0     # acc += ...
    addq    $8, %rax
    addq    %rsi, %r11
    decq    %r10
    jne     .Lsk_loop

    vmulsd  %xmm15, %xmm0, %xmm1    # alpha * acc
    vmovsd  (%rbp), %xmm2           # C[i][j]
    vmulsd  %xmm14, %xmm2, %xmm2    # beta * C[i][j]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp)           # C[i][j] = alpha*acc + beta*C[i][j]
    addq    $8, %rdi
    addq    $8, %rbp
    decq    %r14
    jne     .Lscalar_loop

.Lrow_done:
    addq    %rdx, %r8               # advance A to next row
    addq    %rsi, %rcx              # advance C to next row
    decq    %rbx
    jne     .Lrow_loop

    addq    $24, %rsp
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemm, .-gemm
