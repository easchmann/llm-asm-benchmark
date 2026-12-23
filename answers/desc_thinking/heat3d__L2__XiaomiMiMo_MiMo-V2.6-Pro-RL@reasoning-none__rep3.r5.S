    .section .rodata
    .align 32
.Lc0125:
    .double 0.125, 0.125, 0.125, 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbp
    cmpq    $3, %rsi
    jl      .Ldone
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r15

    movq    %rbp, %rax
    imulq   %rbp, %rax
    movq    %rax, %r9

    movq    %rbp, %r8
    shlq    $3, %r8
    movq    %r9, %r10
    shlq    $3, %r10

    movq    %rbp, %r13
    subq    $2, %r13

.Ltsteps_loop:
    movq    $1, %r14

.Lk_loop:
    movq    $1, %r12

.Lj_loop:
    movq    %r14, %rax
    imulq   %rbp, %rax
    addq    %r12, %rax
    imulq   %rbp, %rax

    leaq    (%rdx, %rax, 8), %r11
    leaq    (%rcx, %rax, 8), %rbx

    movq    $1, %r9

.Li_loop:
    movq    %r13, %rax
    subq    %r9, %rax
    cmpq    $3, %rax
    jl      .Li_tail_scalar

    leaq    (%r11, %r9, 8), %rax
    vmovupd (%rax), %ymm0

    leaq    -8(%rax), %rsi
    vmovupd (%rsi), %ymm1
    leaq    8(%rax), %rsi
    vmovupd (%rsi), %ymm2

    movq    %rax, %rsi
    subq    %r8, %rsi
    vmovupd (%rsi), %ymm3
    movq    %rax, %rsi
    addq    %r8, %rsi
    vmovupd (%rsi), %ymm4
    movq    %rax, %rsi
    subq    %r10, %rsi
    vmovupd (%rsi), %ymm5
    movq    %rax, %rsi
    addq    %r10, %rsi
    vmovupd (%rsi), %ymm6

    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm4, %ymm8
    vaddpd  %ymm5, %ymm6, %ymm9
    vaddpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm7, %ymm9, %ymm7

    vaddpd  %ymm0, %ymm0, %ymm8
    vaddpd  %ymm8, %ymm8, %ymm9
    vaddpd  %ymm8, %ymm9, %ymm8
    vsubpd  %ymm8, %ymm7, %ymm7

    vmovapd .Lc0125(%rip), %ymm10
    vmulpd  %ymm10, %ymm7, %ymm7
    vaddpd  %ymm0, %ymm7, %ymm7

    leaq    (%rbx, %r9, 8), %rsi
    vmovupd %ymm7, (%rsi)

    addq    $4, %r9
    jmp     .Li_loop

.Li_tail_scalar:
    cmpq    %r13, %r9
    jg      .Li_done

.Li_scalar_loop:
    leaq    (%r11, %r9, 8), %rax
    movsd   (%rax), %xmm0

    movsd   -8(%rax), %xmm1
    movsd   8(%rax), %xmm2
    movq    %rax, %rsi
    subq    %r8, %rsi
    movsd   (%rsi), %xmm3
    movq    %rax, %rsi
    addq    %r8, %rsi
    movsd   (%rsi), %xmm4
    movq    %rax, %rsi
    subq    %r10, %rsi
    movsd   (%rsi), %xmm5
    movq    %rax, %rsi
    addq    %r10, %rsi
    movsd   (%rsi), %xmm6

    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm6, %xmm4

    movapd  %xmm0, %xmm7
    addsd   %xmm7, %xmm7
    movapd  %xmm7, %xmm8
    addsd   %xmm8, %xmm8
    addsd   %xmm7, %xmm8
    subsd   %xmm8, %xmm4

    mulsd   .Lc0125(%rip), %xmm4
    addsd   %xmm0, %xmm4

    leaq    (%rbx, %r9, 8), %rsi
    movsd   %xmm4, (%rsi)

    incq    %r9
    cmpq    %r13, %r9
    jle     .Li_scalar_loop

.Li_done:
    incq    %r12
    cmpq    %r13, %r12
    jle     .Lj_loop

    incq    %r14
    cmpq    %r13, %r14
    jle     .Lk_loop

    movq    %rdx, %rsi
    movq    %rcx, %rdx
    movq    %rsi, %rcx

    decq    %r15
    jnz     .Ltsteps_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
