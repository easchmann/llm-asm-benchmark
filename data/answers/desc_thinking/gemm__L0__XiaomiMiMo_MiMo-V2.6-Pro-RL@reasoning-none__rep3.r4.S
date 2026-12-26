    .text
    .globl gemm
    .type  gemm, @function
    .p2align 4
gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      // ni
    movq    %rsi, %r13      // nj
    movq    %rdx, %r14      // nk
    movq    %rcx, %r15      // C base
    movq    %r8,  %rbx      // A base
    movq    %r9,  %r8       // B base

    // scalar copies of alpha/beta
    movapd  %xmm0, %xmm12           // alpha scalar
    movapd  %xmm1, %xmm13           // beta  scalar
    // broadcast versions
    vbroadcastsd %xmm12, %ymm10
    vbroadcastsd %xmm13, %ymm11

    // nj & ~3
    movq    %r13, %r9
    andq    $-4, %r9

    xorq    %rax, %rax              // i = 0

.Li:
    cmpq    %r12, %rax
    jge     .Ldone

    // rdi = &C[i*nj]
    movq    %rax, %rdi
    imulq   %r13, %rdi
    leaq    (%r15, %rdi, 8), %rdi

    // ---- C *= beta ----
    movq    %rdi, %rsi
    movq    %r9,  %rcx
    testq   %rcx, %rcx
    je      .Lb_s
.Lb_vec:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm11, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    subq    $4, %rcx
    jg      .Lb_vec

.Lb_s:
    movq    %r13, %rcx
    subq    %r9,  %rcx
.Lb_s_loop:
    testq   %rcx, %rcx
    jle     .Lk_init
    movsd   (%rsi), %xmm0
    mulsd   %xmm13, %xmm0
    movsd   %xmm0, (%rsi)
    addq    $8, %rsi
    subq    $1, %rcx
    jmp     .Lb_s_loop

.Lk_init:
    // r10 = &A[i*nk]
    movq    %rax, %r10
    imulq   %r14, %r10
    leaq    (%rbx, %r10, 8), %r10

    xorq    %rcx, %rcx              // k = 0
.Lk:
    cmpq    %r14, %rcx
    jge     .Li_next

    // r11 = &B[k*nj]
    movq    %rcx, %r11
    imulq   %r13, %r11
    leaq    (%r8, %r11, 8), %r11

    // v = alpha * A[i*nk+k]  -> ymm14
    movsd   (%r10, %rcx, 8), %xmm14
    mulsd   %xmm12, %xmm14
    vbroadcastsd %xmm14, %ymm14

    // vector j: accumulate to C row
    movq    %r9, %rsi
    movq    %rdi, %rdx              // walks C row
    testq   %rsi, %rsi
    je      .Lj_s_setup
.Lj_vec:
    vmovupd (%rdx), %ymm0
    vmovupd (%r11), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    addq    $32, %r11
    subq    $4, %rsi
    jg      .Lj_vec

.Lj_s_setup:
    movq    %r13, %rsi
    subq    %r9,  %rsi
.Lj_s:
    testq   %rsi, %rsi
    jle     .Lk_next
    movsd   (%rdx), %xmm0
    movsd   (%r11), %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $8, %r11
    subq    $1, %rsi
    jmp     .Lj_s

.Lk_next:
    incq    %rcx
    jmp     .Lk

.Li_next:
    incq    %rax
    jmp     .Li

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
