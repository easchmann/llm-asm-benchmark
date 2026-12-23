    .globl trmv
    .text
    .p2align 4
    .type trmv, @function

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11          # r11 = n
    xorl    %ebx, %ebx          # ebx = i = 0
    jmp     .L_outer_check

.L_outer_loop:
    # Compute row offset: i * n * 8
    movq    %rbx, %r13
    imulq   %r11, %r13
    shlq    $3, %r13

    # r12 = &L[i][0]
    leaq    (%rsi, %r13, 1), %r12

    movq    %rdx, %r14          # r14 = x base
    movq    %rbx, %r15
    incq    %r15                # r15 = i + 1

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Main vectorized loop: 16 elements per iteration
    movq    %r15, %rax
    shrq    $4, %rax
    jz      .L_post_main

.L_body:
    vmovupd (%r12), %ymm4
    addq    $32, %r12
    vmovupd (%r14), %ymm5
    addq    $32, %r14
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd (%r12), %ymm4
    addq    $32, %r12
    vmovupd (%r14), %ymm5
    addq    $32, %r14
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd (%r12), %ymm4
    addq    $32, %r12
    vmovupd (%r14), %ymm5
    addq    $32, %r14
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd (%r12), %ymm4
    addq    $32, %r12
    vmovupd (%r14), %ymm5
    addq    $32, %r14
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    decq    %rax
    jnz     .L_body

.L_post_main:
    # Scalar tail: up to 15 remaining elements
    movq    %r15, %rax
    andq    $15, %rax
    jz      .L_combine

.L_tail:
    movsd   (%r12), %xmm4
    addq    $8, %r12
    movsd   (%r14), %xmm5
    addq    $8, %r14
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0
    decq    %rax
    jnz     .L_tail

.L_combine:
    # Element-wise sum: ymm0 = ymm0 + ymm1 + ymm2 + ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vzeroupper
    addpd   %xmm1, %xmm0          # [s0+s2, s1+s3]
    movhlps %xmm0, %xmm1          # xmm1 = [s1+s3, ...]
    addsd   %xmm1, %xmm0          # xmm0 = [total, s1+s3]

    movsd   %xmm0, (%rcx)
    addq    $8, %rcx

    incq    %rbx
    cmpq    %rbx, %r11
    jl      .L_outer_loop
    jmp     .L_exit

.L_outer_check:
    cmpq    %rbx, %r11
    jge     .L_exit
    jmp     .L_outer_loop

.L_exit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
