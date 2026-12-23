    .text
    .p2align 4
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* RBX = n - 2, RBP = n - 1. */
    movq    %rsi, %rbx
    subq    $2, %rbx
    leaq    -1(%rsi), %rbp

    /* R12 = source, R13 = destination. */
    movq    %rdx, %r12
    movq    %rcx, %r13

    /* R15 = row stride 8*n, R14 = plane stride 8*n*n. */
    movq    %rsi, %r15
    shlq    $3, %r15
    movq    %rsi, %r14
    imulq   %rsi, %r14
    shlq    $3, %r14

    vbroadcastsd .LC_eighth(%rip), %ymm15

.Ltime_loop:
    movq    $2, %rsi

.Lsweep_setup:
    /* Start at (i,j,k) = (1,1,0). */
    leaq    (%r12,%r14), %r8
    addq    %r15, %r8
    leaq    (%r13,%r14), %r9
    addq    %r15, %r9

    movq    %rbx, %rcx

.Li_loop:
    movq    %rbx, %rdx

.Lj_loop:
    movq    $1, %rax

.Lvector_test:
    /* A vector is valid exactly when k+4 <= n-1. */
    leaq    4(%rax), %r10
    cmpq    %rbp, %r10
    jg      .Lscalar_test

    leaq    (%r8,%rax,8), %r10

    vmovupd (%r10), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm1

    /* k-axis second difference. */
    vmovupd -8(%r10), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd 8(%r10), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    /* j-axis second difference, then accumulate it. */
    movq    %r10, %r11
    subq    %r15, %r11
    vmovupd (%r11), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vmovupd (%r10,%r15), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    /* i-axis second difference, then accumulate it. */
    movq    %r10, %r11
    subq    %r14, %r11
    vmovupd (%r11), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vmovupd (%r10,%r14), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)

    addq    $4, %rax
    jmp     .Lvector_test

.Lscalar_test:
    cmpq    %rbp, %rax
    jge     .Lrow_done

    leaq    (%r8,%rax,8), %r10

    vmovsd  (%r10), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    vmovsd  -8(%r10), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  8(%r10), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    movq    %r10, %r11
    subq    %r15, %r11
    vmovsd  (%r11), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%r10,%r15), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    movq    %r10, %r11
    subq    %r14, %r11
    vmovsd  (%r11), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%r10,%r14), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)

    incq    %rax
    jmp     .Lscalar_test

.Lrow_done:
    addq    %r15, %r8
    addq    %r15, %r9
    decq    %rdx
    jnz     .Lj_loop

    /* Advance from the end of this plane to j=1 of the next plane. */
    movq    %rbx, %r10
    imulq   %r15, %r10
    movq    %r14, %r11
    subq    %r10, %r11
    addq    %r11, %r8
    addq    %r11, %r9

    decq    %rcx
    jnz     .Li_loop

    /* Exchange source and destination between the two sweeps. */
    xchgq   %r12, %r13
    decq    %rsi
    jnz     .Lsweep_setup

    decq    %rdi
    jnz     .Ltime_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC_eighth:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
