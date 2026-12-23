    .text
    .globl  mm3
    .type   mm3, @function
    .p2align 4
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    /* Preserve dimensions and E. */
    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8,  %rbx              /* nm */
    movq    %r9,  -48(%rbp)         /* E base */

    /*
     * E = A * B.
     *
     * For each row, zero E's row, then process k in increasing order.
     * The vector loops cover four adjacent columns at a time.
     *
     * rsi = current E row
     * rdx = current element of current A row
     * r11 = B base
     * r9  = nj * 8
     */
    movq    %r12, %rdi
    movq    %r9, %rsi
    movq    16(%rbp), %rdx          /* A */
    movq    24(%rbp), %r11          /* B */
    movq    %r13, %r9
    shlq    $3, %r9

.L_e_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rax
    movq    %r13, %r10
    cmpq    $4, %r10
    jb      .L_e_zero_tail_test

.L_e_zero_vector:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .L_e_zero_vector

.L_e_zero_tail_test:
    testq   %r10, %r10
    jz      .L_e_zero_done

.L_e_zero_scalar:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %r10
    jnz     .L_e_zero_scalar

.L_e_zero_done:
    movq    %r14, %r8               /* nk */
    movq    %r11, %rcx              /* current B element */

.L_e_k:
    vbroadcastsd (%rdx), %ymm1
    addq    $8, %rdx
    movq    %rsi, %rax              /* current E element */
    movq    %r13, %r10              /* columns remaining */
    cmpq    $4, %r10
    jb      .L_e_update_tail_test

.L_e_update_vector:
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rax), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rcx
    addq    $32, %rax
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .L_e_update_vector

.L_e_update_tail_test:
    testq   %r10, %r10
    jz      .L_e_k_done

.L_e_update_scalar:
    vmovsd  (%rcx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rcx
    addq    $8, %rax
    decq    %r10
    jnz     .L_e_update_scalar

.L_e_k_done:
    decq    %r8
    jnz     .L_e_k

    addq    %r9, %rsi
    decq    %rdi
    jnz     .L_e_row

    /*
     * F = C * D.
     *
     * rsi = current F row
     * rdx = current element of current C row
     * r11 = D base
     * r9  = nl * 8
     */
    movq    %r13, %rdi              /* nj rows */
    movq    32(%rbp), %rsi          /* F */
    movq    40(%rbp), %rdx          /* C */
    movq    48(%rbp), %r11          /* D */
    movq    %r15, %r9
    shlq    $3, %r9

.L_f_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rax
    movq    %r15, %r10
    cmpq    $4, %r10
    jb      .L_f_zero_tail_test

.L_f_zero_vector:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .L_f_zero_vector

.L_f_zero_tail_test:
    testq   %r10, %r10
    jz      .L_f_zero_done

.L_f_zero_scalar:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %r10
    jnz     .L_f_zero_scalar

.L_f_zero_done:
    movq    %rbx, %r8               /* nm */
    movq    %r11, %rcx              /* current D element */

.L_f_k:
    vbroadcastsd (%rdx), %ymm1
    addq    $8, %rdx
    movq    %rsi, %rax
    movq    %r15, %r10
    cmpq    $4, %r10
    jb      .L_f_update_tail_test

.L_f_update_vector:
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rax), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rcx
    addq    $32, %rax
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .L_f_update_vector

.L_f_update_tail_test:
    testq   %r10, %r10
    jz      .L_f_k_done

.L_f_update_scalar:
    vmovsd  (%rcx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rcx
    addq    $8, %rax
    decq    %r10
    jnz     .L_f_update_scalar

.L_f_k_done:
    decq    %r8
    jnz     .L_f_k

    addq    %r9, %rsi
    decq    %rdi
    jnz     .L_f_row

    /*
     * G = E * F.
     *
     * rsi = current G row
     * rdx = current element of current E row
     * r11 = F base
     * r9  = nl * 8
     */
    movq    %r12, %rdi              /* ni rows */
    movq    56(%rbp), %rsi          /* G */
    movq    -48(%rbp), %rdx         /* E */
    movq    32(%rbp), %r11          /* F */
    movq    %r15, %r9
    shlq    $3, %r9

.L_g_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rax
    movq    %r15, %r10
    cmpq    $4, %r10
    jb      .L_g_zero_tail_test

.L_g_zero_vector:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .L_g_zero_vector

.L_g_zero_tail_test:
    testq   %r10, %r10
    jz      .L_g_zero_done

.L_g_zero_scalar:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %r10
    jnz     .L_g_zero_scalar

.L_g_zero_done:
    movq    %r13, %r8               /* nj */
    movq    %r11, %rcx              /* current F element */

.L_g_k:
    vbroadcastsd (%rdx), %ymm1
    addq    $8, %rdx
    movq    %rsi, %rax
    movq    %r15, %r10
    cmpq    $4, %r10
    jb      .L_g_update_tail_test

.L_g_update_vector:
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rax), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rcx
    addq    $32, %rax
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .L_g_update_vector

.L_g_update_tail_test:
    testq   %r10, %r10
    jz      .L_g_k_done

.L_g_update_scalar:
    vmovsd  (%rcx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rcx
    addq    $8, %rax
    decq    %r10
    jnz     .L_g_update_scalar

.L_g_k_done:
    decq    %r8
    jnz     .L_g_k

    addq    %r9, %rsi
    decq    %rdi
    jnz     .L_g_row

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
