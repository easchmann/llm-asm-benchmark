    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $80, %rsp

    /* Preserve the runtime dimensions and E base address. */
    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8,  %rbx              /* nm */
    movq    %r9,  -48(%rbp)         /* E */

    /* Local slots:
       -56: nj_bytes, also the B/E row stride
       -64: nl_bytes, also the D/F/G row stride
       -72: A row stride
       -80: C row stride
       -88: nj vector byte limit
       -96: nl vector byte limit
    */
    leaq    0(,%r13,8), %rax
    movq    %rax, -56(%rbp)
    leaq    0(,%r15,8), %rax
    movq    %rax, -64(%rbp)
    leaq    0(,%r14,8), %rax
    movq    %rax, -72(%rbp)
    leaq    0(,%rbx,8), %rax
    movq    %rax, -80(%rbp)

    movq    -56(%rbp), %rax
    andq    $-32, %rax
    movq    %rax, -88(%rbp)
    movq    -64(%rbp), %rax
    andq    $-32, %rax
    movq    %rax, -96(%rbp)

    /* ------------------------------------------------------------------ */
    /* E = A * B                                                          */
    /* ------------------------------------------------------------------ */
    xorl    %eax, %eax              /* i = 0 */
    movq    16(%rbp), %rdi          /* current A row */
    movq    -48(%rbp), %rdx         /* current E row */
    movq    -56(%rbp), %r8          /* B row stride */
    movq    %r8, %r11               /* E row size */
    movq    -88(%rbp), %r9          /* E vector byte limit */

.Lmm3_e_row:
    movq    24(%rbp), %rsi          /* B row zero */

    /* k = 0: initialize E[i,j], without reading its old contents. */
    vbroadcastsd (%rdi), %ymm0
    xorl    %r10d, %r10d
    testq   %r9, %r9
    jz      .Lmm3_e_init_tail_test

.Lmm3_e_init_vector:
    vmovupd (%rsi,%r10), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%rdx,%r10)
    addq    $32, %r10
    cmpq    %r9, %r10
    jb      .Lmm3_e_init_vector

.Lmm3_e_init_tail_test:
    cmpq    %r11, %r10
    jae     .Lmm3_e_init_done

.Lmm3_e_init_scalar:
    vmovsd  (%rsi,%r10), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%rdx,%r10)
    addq    $8, %r10
    cmpq    %r11, %r10
    jb      .Lmm3_e_init_scalar

.Lmm3_e_init_done:
    movq    $1, %rcx
    cmpq    %r14, %rcx
    jae     .Lmm3_e_row_done

.Lmm3_e_k_loop:
    addq    %r8, %rsi               /* advance to B[k] */
    vbroadcastsd (%rdi,%rcx,8), %ymm0
    xorl    %r10d, %r10d
    testq   %r9, %r9
    jz      .Lmm3_e_accum_tail_test

.Lmm3_e_accum_vector:
    vmovupd (%rsi,%r10), %ymm1
    vmovupd (%rdx,%r10), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r10)
    addq    $32, %r10
    cmpq    %r9, %r10
    jb      .Lmm3_e_accum_vector

.Lmm3_e_accum_tail_test:
    cmpq    %r11, %r10
    jae     .Lmm3_e_k_done

.Lmm3_e_accum_scalar:
    vmovsd  (%rsi,%r10), %xmm1
    vmovsd  (%rdx,%r10), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r10)
    addq    $8, %r10
    cmpq    %r11, %r10
    jb      .Lmm3_e_accum_scalar

.Lmm3_e_k_done:
    incq    %rcx
    cmpq    %r14, %rcx
    jb      .Lmm3_e_k_loop

.Lmm3_e_row_done:
    incq    %rax
    addq    -72(%rbp), %rdi         /* next A row */
    addq    %r11, %rdx              /* next E row */
    cmpq    %r12, %rax
    jb      .Lmm3_e_row

    /* ------------------------------------------------------------------ */
    /* F = C * D                                                          */
    /* ------------------------------------------------------------------ */
    xorl    %eax, %eax              /* i = 0 */
    movq    40(%rbp), %rdi          /* current C row */
    movq    32(%rbp), %rdx          /* current F row */
    movq    -64(%rbp), %r8          /* D row stride */
    movq    %r8, %r11               /* F row size */
    movq    -96(%rbp), %r9          /* F vector byte limit */

.Lmm3_f_row:
    movq    48(%rbp), %rsi          /* D row zero */

    /* k = 0: initialize F[i,j]. */
    vbroadcastsd (%rdi), %ymm0
    xorl    %r10d, %r10d
    testq   %r9, %r9
    jz      .Lmm3_f_init_tail_test

.Lmm3_f_init_vector:
    vmovupd (%rsi,%r10), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%rdx,%r10)
    addq    $32, %r10
    cmpq    %r9, %r10
    jb      .Lmm3_f_init_vector

.Lmm3_f_init_tail_test:
    cmpq    %r11, %r10
    jae     .Lmm3_f_init_done

.Lmm3_f_init_scalar:
    vmovsd  (%rsi,%r10), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%rdx,%r10)
    addq    $8, %r10
    cmpq    %r11, %r10
    jb      .Lmm3_f_init_scalar

.Lmm3_f_init_done:
    movq    $1, %rcx
    cmpq    %rbx, %rcx
    jae     .Lmm3_f_row_done

.Lmm3_f_k_loop:
    addq    %r8, %rsi               /* advance to D[k] */
    vbroadcastsd (%rdi,%rcx,8), %ymm0
    xorl    %r10d, %r10d
    testq   %r9, %r9
    jz      .Lmm3_f_accum_tail_test

.Lmm3_f_accum_vector:
    vmovupd (%rsi,%r10), %ymm1
    vmovupd (%rdx,%r10), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r10)
    addq    $32, %r10
    cmpq    %r9, %r10
    jb      .Lmm3_f_accum_vector

.Lmm3_f_accum_tail_test:
    cmpq    %r11, %r10
    jae     .Lmm3_f_k_done

.Lmm3_f_accum_scalar:
    vmovsd  (%rsi,%r10), %xmm1
    vmovsd  (%rdx,%r10), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r10)
    addq    $8, %r10
    cmpq    %r11, %r10
    jb      .Lmm3_f_accum_scalar

.Lmm3_f_k_done:
    incq    %rcx
    cmpq    %rbx, %rcx
    jb      .Lmm3_f_k_loop

.Lmm3_f_row_done:
    incq    %rax
    addq    -80(%rbp), %rdi         /* next C row */
    addq    %r11, %rdx              /* next F row */
    cmpq    %r13, %rax
    jb      .Lmm3_f_row

    /* ------------------------------------------------------------------ */
    /* G = E * F                                                          */
    /* ------------------------------------------------------------------ */
    xorl    %eax, %eax              /* i = 0 */
    movq    -48(%rbp), %rdi         /* current E row */
    movq    56(%rbp), %rdx          /* current G row */
    movq    -64(%rbp), %r8          /* F row stride */
    movq    %r8, %r11               /* G row size */
    movq    -96(%rbp), %r9          /* G vector byte limit */

.Lmm3_g_row:
    movq    32(%rbp), %rsi          /* F row zero */

    /* k = 0: initialize G[i,j], whose incoming value is undefined. */
    vbroadcastsd (%rdi), %ymm0
    xorl    %r10d, %r10d
    testq   %r9, %r9
    jz      .Lmm3_g_init_tail_test

.Lmm3_g_init_vector:
    vmovupd (%rsi,%r10), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%rdx,%r10)
    addq    $32, %r10
    cmpq    %r9, %r10
    jb      .Lmm3_g_init_vector

.Lmm3_g_init_tail_test:
    cmpq    %r11, %r10
    jae     .Lmm3_g_init_done

.Lmm3_g_init_scalar:
    vmovsd  (%rsi,%r10), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%rdx,%r10)
    addq    $8, %r10
    cmpq    %r11, %r10
    jb      .Lmm3_g_init_scalar

.Lmm3_g_init_done:
    movq    $1, %rcx
    cmpq    %r13, %rcx
    jae     .Lmm3_g_row_done

.Lmm3_g_k_loop:
    addq    %r8, %rsi               /* advance to F[k] */
    vbroadcastsd (%rdi,%rcx,8), %ymm0
    xorl    %r10d, %r10d
    testq   %r9, %r9
    jz      .Lmm3_g_accum_tail_test

.Lmm3_g_accum_vector:
    vmovupd (%rsi,%r10), %ymm1
    vmovupd (%rdx,%r10), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r10)
    addq    $32, %r10
    cmpq    %r9, %r10
    jb      .Lmm3_g_accum_vector

.Lmm3_g_accum_tail_test:
    cmpq    %r11, %r10
    jae     .Lmm3_g_k_done

.Lmm3_g_accum_scalar:
    vmovsd  (%rsi,%r10), %xmm1
    vmovsd  (%rdx,%r10), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r10)
    addq    $8, %r10
    cmpq    %r11, %r10
    jb      .Lmm3_g_accum_scalar

.Lmm3_g_k_done:
    incq    %rcx
    cmpq    %r13, %rcx
    jb      .Lmm3_g_k_loop

.Lmm3_g_row_done:
    incq    %rax
    addq    -56(%rbp), %rdi         /* next E row */
    addq    %r11, %rdx              /* next G row */
    cmpq    %r12, %rax
    jb      .Lmm3_g_row

    vzeroupper
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
