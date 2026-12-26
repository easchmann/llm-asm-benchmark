    .text
    .globl gesummv
    .p2align 4

gesummv:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp

    movsd  %xmm0, -8(%rbp)
    movsd  %xmm1, -16(%rbp)

    mov    %rdi, %r11
    mov    %rsi, %r12
    mov    %rdx, %r13
    mov    %rcx, %r14
    mov    %r8,  %rsi
    mov    %r9,  %r15
    xor    %rbx, %rbx

    lea    (, %r11, 8), %rcx

.outer_loop:
    vzeroall
    xorps  %xmm8, %xmm8
    xorps  %xmm9, %xmm9
    xor    %r10, %r10
    mov    %r11, %rax

.vec_loop:
    cmp    $4, %rax
    jbe    .tail_loop
    vmovupd (%r12, %r10, 8), %ymm4
    vmovupd (%rsi, %r10, 8), %ymm5
    vfmadd213pd %ymm4, %ymm5, %ymm2
    vmovupd (%r13, %r10, 8), %ymm4
    vmovupd (%rsi, %r10, 8), %ymm5
    vfmadd213pd %ymm4, %ymm5, %ymm3
    add    $4, %r10
    sub    $4, %rax
    jmp    .vec_loop

.tail_loop:
    test   %rax, %rax
    je     .sum_up
    movsd  (%r12, %r10, 8), %xmm0
    mulsd  (%rsi, %r10, 8), %xmm0
    addsd  %xmm0, %xmm8
    movsd  (%r13, %r10, 8), %xmm1
    mulsd  (%rsi, %r10, 8), %xmm1
    addsd  %xmm1, %xmm9
    inc    %r10
    dec    %rax
    jmp    .tail_loop

.sum_up:
    vextractf128 $0, %ymm2, %xmm10
    vextractf128 $1, %ymm2, %xmm11
    vaddpd     %xmm11, %xmm10, %xmm10
    shufpd     $0x1, %xmm10, %xmm10, %xmm11
    addsd      %xmm11, %xmm10, %xmm10

    vextractf128 $0, %ymm3, %xmm11
    vextractf128 $1, %ymm3, %xmm12
    vaddpd     %xmm12, %xmm11, %xmm11
    shufpd     $0x1, %xmm11, %xmm11, %xmm12
    addsd      %xmm12, %xmm11, %xmm11

    addsd  %xmm8, %xmm10
    addsd  %xmm9, %xmm11

    mulsd  -8(%rbp), %xmm10
    movsd  %xmm10, (%r14, %rbx, 8)

    mulsd  -16(%rbp), %xmm11
    addsd  %xmm11, %xmm10
    movsd  %xmm10, (%r15, %rbx, 8)

    add    %rcx, %r12
    add    %rcx, %r13
    inc    %rbx
    cmp    %r11, %rbx
    jb     .outer_loop

    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
