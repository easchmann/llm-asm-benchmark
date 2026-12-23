.section .rodata
.align 32
.LC0:
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125

.text
.globl heat3d
heat3d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r12        # r12 = tsteps
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = B

    # rbx = n*n*8 (i-stride in bytes)
    movq    %r13, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    movq    %rax, %rbx

    # rbp = n*8 (j-stride in bytes)
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %rbp

    # Load 0.125 constant into ymm0 (4 copies for 4 doubles)
    vmovupd .LC0(%rip), %ymm0

.Lt_loop:
    # ===== Sweep 1: read A, write B =====
    leaq    8(%r14, %rbx, 1), %r8
    addq    %rbp, %r8
    leaq    8(%r15, %rbx, 1), %r9
    addq    %rbp, %r9

    movq    %r13, %rsi
    subq    $2, %rsi

.Li1:
    movq    %r13, %rdx
    subq    $2, %rdx

.Lj1:
    movq    %r8, %r10
    subq    %rbx, %r10
    movq    %r8, %r11
    subq    %rbp, %r11

    movq    %r13, %rcx
    subq    $2, %rcx

    movq    %rcx, %rax
    shrq    $2, %rax
    andq    $3, %rcx

    testq   %rax, %rax
    jz      .Lk1_tail

.Lk1_avx:
    vmovupd (%r8), %ymm1
    vmovupd (%r8, %rbx, 1), %ymm2
    vmovupd (%r10), %ymm3
    vmovupd (%r8, %rbp, 1), %ymm4
    vmovupd (%r11), %ymm5
    vmovupd 8(%r8), %ymm6
    vmovupd -8(%r8), %ymm7

    vaddpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm1
    vaddpd  %ymm1, %ymm6, %ymm1
    vaddpd  %ymm1, %ymm7, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1

    vmovupd %ymm1, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    decq    %rax
    jnz     .Lk1_avx

.Lk1_tail:
    testq   %rcx, %rcx
    jz      .Lj1_adv

.Lk1t:
    movsd   (%r8), %xmm1
    movsd   (%r8, %rbx, 1), %xmm2
    movsd   (%r10), %xmm3
    movsd   (%r8, %rbp, 1), %xmm4
    movsd   (%r11), %xmm5
    movsd   8(%r8), %xmm6
    movsd   -8(%r8), %xmm7

    addsd   %xmm1, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1
    addsd   %xmm7, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Lk1t

.Lj1_adv:
    addq    %rbp, %r8
    addq    %rbp, %r9
    decq    %rdx
    jnz     .Lj1

    addq    %rbx, %r8
    addq    %rbx, %r9
    decq    %rsi
    jnz     .Li1

    # ===== Sweep 2: read B, write A =====
    leaq    8(%r15, %rbx, 1), %r8
    addq    %rbp, %r8
    leaq    8(%r14, %rbx, 1), %r9
    addq    %rbp, %r9

    movq    %r13, %rsi
    subq    $2, %rsi

.Li2:
    movq    %r13, %rdx
    subq    $2, %rdx

.Lj2:
    movq    %r8, %r10
    subq    %rbx, %r10
    movq    %r8, %r11
    subq    %rbp, %r11

    movq    %r13, %rcx
    subq    $2, %rcx

    movq    %rcx, %rax
    shrq    $2, %rax
    andq    $3, %rcx

    testq   %rax, %rax
    jz      .Lk2_tail

.Lk2_avx:
    vmovupd (%r8), %ymm1
    vmovupd (%r8, %rbx, 1), %ymm2
    vmovupd (%r10), %ymm3
    vmovupd (%r8, %rbp, 1), %ymm4
    vmovupd (%r11), %ymm5
    vmovupd 8(%r8), %ymm6
    vmovupd -8(%r8), %ymm7

    vaddpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm1
    vaddpd  %ymm1, %ymm6, %ymm1
    vaddpd  %ymm1, %ymm7, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1

    vmovupd %ymm1, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    decq    %rax
    jnz     .Lk2_avx

.Lk2_tail:
    testq   %rcx, %rcx
    jz      .Lj2_adv

.Lk2t:
    movsd   (%r8), %xmm1
    movsd   (%r8, %rbx, 1), %xmm2
    movsd   (%r10), %xmm3
    movsd   (%r8, %rbp, 1), %xmm4
    movsd   (%r11), %xmm5
    movsd   8(%r8), %xmm6
    movsd   -8(%r8), %xmm7

    addsd   %xmm1, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1
    addsd   %xmm7, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Lk2t

.Lj2_adv:
    addq    %rbp, %r8
    addq    %rbp, %r9
    decq    %rdx
    jnz     .Lj2

    addq    %rbx, %r8
    addq    %rbx, %r9
    decq    %rsi
    jnz     .Li2

    decq    %r12
    jnz     .Lt_loop

    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
