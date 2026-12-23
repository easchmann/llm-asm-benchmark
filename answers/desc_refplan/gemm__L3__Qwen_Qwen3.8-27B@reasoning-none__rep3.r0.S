    .text
    .globl gemm
    .type  gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm1, %ymm5
    movq    %rsi, %rbx
    andq    $-4, %rbx

    movq    %rdi, %r12
    movq    %r8,  %r13
    movq    %rcx, %r14
    movq    %r9,  %r15

.Li:
    testq   %r12, %r12
    je      .Lend

    movq    %r14, %rax
    movq    %rbx, %rcx
.Lbv:
    testq   %rcx, %rcx
    je      .Lbs
    vmovupd (%rax), %ymm3
    vmulupd %ymm5, %ymm3, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lbv
.Lbs:
    movq    %rbx, %rcx
    movq    %rsi, %rdi
    cmpq    %rdi, %rcx
    jge     .Lbd
.Lbsl:
    movsd   (%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm4
    movsd   %xmm4, (%rax)
    addq    $8, %rax
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jl      .Lbsl
.Lbd:

    movq    $0, %r11
.Lk:
    cmpq    %rdx, %r11
    jge     .Lra

    leaq    (%r13, %r11, 8), %rax
    movsd   (%rax), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm4
    vbroadcastsd %xmm4, %ymm2

    movq    %rsi, %rcx
    imulq   %r11, %rcx
    shlj    $3, %rcx
    leaq    (%r15, %rcx), %r10

    movq    %r14, %rcx
    movq    %rbx, %rdi
.Lkv:
    testq   %rdi, %rdi
    je      .Lks
    vmovupd (%r10), %ymm3
    vmulupd %ymm2, %ymm3, %ymm4
    vmovupd (%rcx), %ymm3
    vaddupd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)
    addq    $32, %r10
    addq    $32, %rcx
    subq    $4, %rdi
    jmp     .Lkv
.Lks:
    movq    %rcx, %rax
    movq    %rbx, %rdi
    movq    %rsi, %rcx
    cmpq    %rcx, %rdi
    jge     .Lkn
.Lksl:
    movsd   (%r10), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm4
    movsd   (%rax), %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    movsd   %xmm4, (%rax)
    addq    $8, %r10
    addq    $8, %rax
    addq    $1, %rdi
    cmpq    %rcx, %rdi
    jl      .Lksl
.Lkn:
    addq    $1, %r11
    jmp     .Lk

.Lra:
    leaq    (%r13, %rdx, 8), %r13
    leaq    (%r14, %rsi, 8), %r14
    subq    $1, %r12
    jmp     .Li

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
