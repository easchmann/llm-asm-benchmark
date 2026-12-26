    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    /* Preserve the dimensions and E across all three products. */
    movq    %rdi, %r12              /* r12 = ni */
    movq    %rsi, %r13              /* r13 = nj */
    movq    %rdx, %r14              /* r14 = nk */
    movq    %rcx, %r15              /* r15 = nl */
    movq    %r8,  %rbx              /* rbx = nm */
    movq    %r9,  -48(%rbp)         /* local slot = E */

    /*
     * E = A * B
     * R = ni, P = nk, Q = nj.
     * rdi = E row, rsi = A row, rcx = B/E row stride in bytes.
     */
    movq    -48(%rbp), %rdi
    movq    16(%rbp), %rsi          /* A */
    leaq    (,%r13,8), %rcx
    movq    %r12, %r10

.Lmm3_e_row:
    xorl    %r11d, %r11d            /* current column byte offset */
    movq    %rcx, %rax
    andq    $-32, %rax              /* bytes covered by full vectors */
    testq   %rax, %rax
    jz      .Lmm3_e_scalar_test

.Lmm3_e_vector:
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %r8
    movq    24(%rbp), %rdx          /* B */
    addq    %r11, %rdx
    movq    %r14, %r9               /* nk iterations */

.Lmm3_e_vector_inner:
    vbroadcastsd (%r8), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %r8
    addq    %rcx, %rdx
    decq    %r9
    jnz     .Lmm3_e_vector_inner

    vmovupd %ymm0, (%rdi,%r11)
    addq    $32, %r11
    cmpq    %rax, %r11
    jb      .Lmm3_e_vector

.Lmm3_e_scalar_test:
    cmpq    %rcx, %r11
    jae     .Lmm3_e_row_done

.Lmm3_e_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rsi, %r8
    movq    24(%rbp), %rdx          /* B */
    addq    %r11, %rdx
    movq    %r14, %r9

.Lmm3_e_scalar_inner:
    vmovsd  (%r8), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r8
    addq    %rcx, %rdx
    decq    %r9
    jnz     .Lmm3_e_scalar_inner

    vmovsd  %xmm0, (%rdi,%r11)
    addq    $8, %r11
    cmpq    %rcx, %r11
    jb      .Lmm3_e_scalar

.Lmm3_e_row_done:
    leaq    (%rsi,%r14,8), %rsi     /* next A row */
    addq    %rcx, %rdi              /* next E row */
    decq    %r10
    jnz     .Lmm3_e_row

    /*
     * F = C * D
     * R = nj, P = nm, Q = nl.
     */
    movq    32(%rbp), %rdi          /* F */
    movq    40(%rbp), %rsi          /* C */
    leaq    (,%r15,8), %rcx
    movq    %r13, %r10

.Lmm3_f_row:
    xorl    %r11d, %r11d
    movq    %rcx, %rax
    andq    $-32, %rax
    testq   %rax, %rax
    jz      .Lmm3_f_scalar_test

.Lmm3_f_vector:
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %r8
    movq    48(%rbp), %rdx          /* D */
    addq    %r11, %rdx
    movq    %rbx, %r9               /* nm iterations */

.Lmm3_f_vector_inner:
    vbroadcastsd (%r8), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %r8
    addq    %rcx, %rdx
    decq    %r9
    jnz     .Lmm3_f_vector_inner

    vmovupd %ymm0, (%rdi,%r11)
    addq    $32, %r11
    cmpq    %rax, %r11
    jb      .Lmm3_f_vector

.Lmm3_f_scalar_test:
    cmpq    %rcx, %r11
    jae     .Lmm3_f_row_done

.Lmm3_f_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rsi, %r8
    movq    48(%rbp), %rdx          /* D */
    addq    %r11, %rdx
    movq    %rbx, %r9

.Lmm3_f_scalar_inner:
    vmovsd  (%r8), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r8
    addq    %rcx, %rdx
    decq    %r9
    jnz     .Lmm3_f_scalar_inner

    vmovsd  %xmm0, (%rdi,%r11)
    addq    $8, %r11
    cmpq    %rcx, %r11
    jb      .Lmm3_f_scalar

.Lmm3_f_row_done:
    leaq    (%rsi,%rbx,8), %rsi     /* next C row */
    addq    %rcx, %rdi              /* next F row */
    decq    %r10
    jnz     .Lmm3_f_row

    /*
     * G = E * F
     * R = ni, P = nj, Q = nl.
     */
    movq    56(%rbp), %rdi          /* G */
    movq    -48(%rbp), %rsi         /* E */
    leaq    (,%r15,8), %rcx
    movq    %r12, %r10

.Lmm3_g_row:
    xorl    %r11d, %r11d
    movq    %rcx, %rax
    andq    $-32, %rax
    testq   %rax, %rax
    jz      .Lmm3_g_scalar_test

.Lmm3_g_vector:
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %r8
    movq    32(%rbp), %rdx          /* F */
    addq    %r11, %rdx
    movq    %r13, %r9               /* nj iterations */

.Lmm3_g_vector_inner:
    vbroadcastsd (%r8), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %r8
    addq    %rcx, %rdx
    decq    %r9
    jnz     .Lmm3_g_vector_inner

    vmovupd %ymm0, (%rdi,%r11)
    addq    $32, %r11
    cmpq    %rax, %r11
    jb      .Lmm3_g_vector

.Lmm3_g_scalar_test:
    cmpq    %rcx, %r11
    jae     .Lmm3_g_row_done

.Lmm3_g_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rsi, %r8
    movq    32(%rbp), %rdx          /* F */
    addq    %r11, %rdx
    movq    %r13, %r9

.Lmm3_g_scalar_inner:
    vmovsd  (%r8), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r8
    addq    %rcx, %rdx
    decq    %r9
    jnz     .Lmm3_g_scalar_inner

    vmovsd  %xmm0, (%rdi,%r11)
    addq    $8, %r11
    cmpq    %rcx, %r11
    jb      .Lmm3_g_scalar

.Lmm3_g_row_done:
    leaq    (%rsi,%r13,8), %rsi     /* next E row */
    addq    %rcx, %rdi              /* next G row */
    decq    %r10
    jnz     .Lmm3_g_row

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
