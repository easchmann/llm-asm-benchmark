    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rcx, %r12
    movq    %r8,  %r13
    movq    %r9,  %r14

    movq    %rdi, %r15
    movq    %rsi, %rbx
    movq    %rdx, %rbp

    movsd   %xmm0, %xmm10

    movq    %rbx, %rdi
    salq    $3, %rdi

    xorq    %r9, %r9

.Li_loop:
    cmpq    %r15, %r9
    jge     .Li_end

    movq    %r9, %r11
    imulq   %rdi, %r11
    addq    %r12, %r11

    movq    %r9, %r10
    imulq   %rbp, %r10
    salq    $3, %r10
    addq    %r13, %r10

    movq    %r11, %rdx
    movq    %rbx, %rcx

.Lscale_loop:
    testq   %rcx, %rcx
    jz      .Lscale_end
    movsd   (%rdx), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lscale_loop
.Lscale_end:

    xorq    %r8, %r8

.Lk_loop:
    cmpq    %rbp, %r8
    jge     .Lk_end

    movsd   (%r10), %xmm0
    mulsd   %xmm10, %xmm0

    movq    %r8, %rsi
    imulq   %rdi, %rsi
    addq    %r14, %rsi

    movq    %r11, %rdx
    movq    %rbx, %rcx

    cmpq    $4, %rcx
    jl      .Lj_scalar

    vbroadcastsd %xmm0, %ymm1

.Lj_vec:
    cmpq    $4, %rcx
    jl      .Lj_scalar

    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vfmadd231pd %ymm2, %ymm1, %ymm3
    vmovupd %ymm3, (%rdx)

    addq    $32, %rdx
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lj_vec

.Lj_scalar:
    testq   %rcx, %rcx
    jz      .Lj_end

    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%rdx), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx)

    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lj_scalar

.Lj_end:
    addq    $8, %r10
    incq    %r8
    jmp     .Lk_loop

.Lk_end:
    incq    %r9
    jmp     .Li_loop

.Li_end:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
