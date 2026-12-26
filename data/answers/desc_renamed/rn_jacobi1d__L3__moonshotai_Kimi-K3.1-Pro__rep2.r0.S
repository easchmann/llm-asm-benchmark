    .section .rodata
    .p2align 5
.LCthree:
    .double 3.0, 3.0, 3.0, 3.0

    .text
    .p2align 4
    .globl avg3_sweeps
    .type avg3_sweeps, @function
avg3_sweeps:
    # rdi = w, rsi = reps, rdx = u, rcx = len
    movq    %rcx, %r8
    subq    $2, %r8                 # number of interior elements
    movq    %rsi, %r9               # remaining sweeps
    vmovapd .LCthree(%rip), %ymm3

.Lsweep:
    # w[i] = (u[i-1] + u[i] + u[i+1]) / 3
    leaq    8(%rdx), %r10           # &u[1]
    leaq    8(%rdi), %r11           # &w[1]
    movq    %r8, %rax
    cmpq    $4, %rax
    jb      .Lw_tail_test

.Lw_vector:
    vmovupd -8(%r10), %ymm0
    vmovupd (%r10), %ymm1
    vmovupd 8(%r10), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lw_vector

.Lw_tail_test:
    testq   %rax, %rax
    jz      .Lw_done

.Lw_scalar:
    vmovsd  -8(%r10), %xmm0
    vaddsd  (%r10), %xmm0, %xmm0
    vaddsd  8(%r10), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Lw_scalar

.Lw_done:
    # u[i] = (w[i-1] + w[i] + w[i+1]) / 3
    leaq    8(%rdi), %r10           # &w[1]
    leaq    8(%rdx), %r11           # &u[1]
    movq    %r8, %rax
    cmpq    $4, %rax
    jb      .Lu_tail_test

.Lu_vector:
    vmovupd -8(%r10), %ymm0
    vmovupd (%r10), %ymm1
    vmovupd 8(%r10), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lu_vector

.Lu_tail_test:
    testq   %rax, %rax
    jz      .Lu_done

.Lu_scalar:
    vmovsd  -8(%r10), %xmm0
    vaddsd  (%r10), %xmm0, %xmm0
    vaddsd  8(%r10), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Lu_scalar

.Lu_done:
    decq    %r9
    jnz     .Lsweep

    vzeroupper
    ret
    .size avg3_sweeps, .-avg3_sweeps

    .section .note.GNU-stack,"",@progbits
