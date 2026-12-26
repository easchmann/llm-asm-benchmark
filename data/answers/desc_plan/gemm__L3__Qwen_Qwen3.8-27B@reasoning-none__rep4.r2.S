    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    subq    $32, %rsp

    # Save alpha, beta
    movsd   %xmm0, 48(%rsp)
    movsd   %xmm1, 56(%rsp)

    # Save bases and dimensions
    movq    %rcx, %rbx         # C base
    movq    %r8,  %r12         # A base
    movq    %r9,  %r13         # B base
    movq    %rdi, %r14         # ni
    movq    %rsi, %r15         # nj
    movq    %rdx, %r10         # nk

    # B stride in bytes: nj * 8
    movq    %r15, %r11
    shlq    $3, %r11           # r11 = nj * 8

    # i = 0
    xorl    %ebp, %ebp

.Li_loop:
    # A[i] row
    movq    %rbp, %rax
    imulq   %r10, %rax
    leaq    (%r12, %rax, 8), %r8    # r8 = &A[i][0]

    # C[i] row
    movq    %rbp, %rax
    imulq   %r15, %rax
    leaq    (%rbx, %rax, 8), %rcx   # rcx = &C[i][0]

    # j = 0
    xorl    %esi, %esi

    # Vectorized part: process 4 j's at a time
.Lvec_j:
    # Check if we have at least 4 elements left
    movq    %rsi, %rax
    addq    $4, %rax
    cmpq    %r15, %rax
    jg      .Lscalar_j

    vpxorq  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx

.Lvec_k:
    movsd   (%r8, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # B[k][j_start] = B[k*nj + j_start]
    movq    %rdx, %rax
    imulq   %r11, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %rsi, 8), %rax
    vmovupd (%rax), %ymm2

    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %rdx
    cmpq    %r10, %rdx
    jl      .Lvec_k

    # Final scaling: C[i][j] = alpha * acc + beta * C[i][j]
    leaq    (%rcx, %rsi, 8), %rax
    vmovupd (%rax), %ymm4

    movsd   48(%rsp), %xmm5
    vbroadcastsd %xmm5, %ymm5
    movsd   56(%rsp), %xmm6
    vbroadcastsd %xmm6, %ymm6

    vmulpd  %ymm0, %ymm5, %ymm0
    vmulpd  %ymm4, %ymm6, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)

    addq    $4, %rsi
    cmpq    %r15, %rsi
    jl      .Lvec_j

.Lscalar_j:
    # Handle remaining j elements (1, 2, or 3)
    cmpq    %r15, %rsi
    jge     .Lnext_i

    vpxorq  %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx

.Lscalar_k:
    movsd   (%r8, %rdx, 8), %xmm1
    movq    %rdx, %rax
    imulq   %r11, %rax
    leaq    (%r13, %rax), %rax
    leaq    (%rax, %rsi, 8), %rax
    movsd   (%rax), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    cmpq    %r10, %rdx
    jl      .Lscalar_k

    # Final scaling for scalar element
    leaq    (%rcx, %rsi, 8), %rax
    movsd   (%rax), %xmm3
    movsd   48(%rsp), %xmm5
    movsd   56(%rsp), %xmm6
    vmulpd  %xmm0, %xmm5, %xmm0
    vmulpd  %xmm3, %xmm6, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    movsd   %xmm0, (%rax)

    addq    $1, %rsi
    cmpq    %r15, %rsi
    jl      .Lscalar_j

.Lnext_i:
    incq    %rbp
    cmpq    %r14, %rbp
    jl      .Li_loop

    addq    $32, %rsp
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gemm, .-gemm
