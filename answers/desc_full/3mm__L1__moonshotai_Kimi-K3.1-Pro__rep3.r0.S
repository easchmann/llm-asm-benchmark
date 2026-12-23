    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $96, %rsp
    cld

    /* Save arguments in the stack frame. */
    movq    %rdi, -8(%rbp)          /* ni */
    movq    %rsi, -16(%rbp)         /* nj */
    movq    %rdx, -24(%rbp)         /* nk */
    movq    %rcx, -32(%rbp)         /* nl */
    movq    %r8,  -40(%rbp)         /* nm */
    movq    %r9,  -48(%rbp)         /* E */

    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)         /* A */
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)         /* B */
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)         /* F */
    movq    40(%rbp), %rax
    movq    %rax, -80(%rbp)         /* C */
    movq    48(%rbp), %rax
    movq    %rax, -88(%rbp)         /* D */
    movq    56(%rbp), %rax
    movq    %rax, -96(%rbp)         /* G */

    /*
     * E = A * B
     *
     * r10 = i, r11 = k, rdx = j
     * r8  = current E row
     * r9  = current A row
     * rcx = current B row
     * rsi = nj rounded down to a multiple of four
     */
    xorl    %r10d, %r10d
.L_e_outer:
    cmpq    -8(%rbp), %r10
    jge     .L_f_start

    movq    %r10, %rax
    imulq   -16(%rbp), %rax
    movq    -48(%rbp), %r8
    leaq    (%r8,%rax,8), %r8

    /* Zero the current E row. */
    movq    %r8, %rdi
    movq    -16(%rbp), %rcx
    xorl    %eax, %eax
    rep stosq

    movq    %r10, %rax
    imulq   -24(%rbp), %rax
    movq    -56(%rbp), %r9
    leaq    (%r9,%rax,8), %r9

    movq    -16(%rbp), %rsi
    andq    $-4, %rsi

    xorl    %r11d, %r11d
.L_e_k:
    cmpq    -24(%rbp), %r11
    jge     .L_e_next_i

    movq    %r11, %rax
    imulq   -16(%rbp), %rax
    movq    -64(%rbp), %rcx
    leaq    (%rcx,%rax,8), %rcx

    vbroadcastsd (%r9,%r11,8), %ymm0
    xorl    %edx, %edx

.L_e_vector:
    cmpq    %rsi, %rdx
    jge     .L_e_tail

    vmovupd (%r8,%rdx,8), %ymm2
    vmulpd  (%rcx,%rdx,8), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rdx,8)

    addq    $4, %rdx
    jmp     .L_e_vector

.L_e_tail:
    cmpq    -16(%rbp), %rdx
    jge     .L_e_next_k

    vmovsd  (%r8,%rdx,8), %xmm2
    vmulsd  (%rcx,%rdx,8), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rdx,8)

    incq    %rdx
    jmp     .L_e_tail

.L_e_next_k:
    incq    %r11
    jmp     .L_e_k

.L_e_next_i:
    incq    %r10
    jmp     .L_e_outer

    /*
     * F = C * D
     *
     * r10 = i, r11 = k, rdx = j
     * r8  = current F row
     * r9  = current C row
     * rcx = current D row
     * rsi = nl rounded down to a multiple of four
     */
.L_f_start:
    xorl    %r10d, %r10d
.L_f_outer:
    cmpq    -16(%rbp), %r10
    jge     .L_g_start

    movq    %r10, %rax
    imulq   -32(%rbp), %rax
    movq    -72(%rbp), %r8
    leaq    (%r8,%rax,8), %r8

    /* Zero the current F row. */
    movq    %r8, %rdi
    movq    -32(%rbp), %rcx
    xorl    %eax, %eax
    rep stosq

    movq    %r10, %rax
    imulq   -40(%rbp), %rax
    movq    -80(%rbp), %r9
    leaq    (%r9,%rax,8), %r9

    movq    -32(%rbp), %rsi
    andq    $-4, %rsi

    xorl    %r11d, %r11d
.L_f_k:
    cmpq    -40(%rbp), %r11
    jge     .L_f_next_i

    movq    %r11, %rax
    imulq   -32(%rbp), %rax
    movq    -88(%rbp), %rcx
    leaq    (%rcx,%rax,8), %rcx

    vbroadcastsd (%r9,%r11,8), %ymm0
    xorl    %edx, %edx

.L_f_vector:
    cmpq    %rsi, %rdx
    jge     .L_f_tail

    vmovupd (%r8,%rdx,8), %ymm2
    vmulpd  (%rcx,%rdx,8), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rdx,8)

    addq    $4, %rdx
    jmp     .L_f_vector

.L_f_tail:
    cmpq    -32(%rbp), %rdx
    jge     .L_f_next_k

    vmovsd  (%r8,%rdx,8), %xmm2
    vmulsd  (%rcx,%rdx,8), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rdx,8)

    incq    %rdx
    jmp     .L_f_tail

.L_f_next_k:
    incq    %r11
    jmp     .L_f_k

.L_f_next_i:
    incq    %r10
    jmp     .L_f_outer

    /*
     * G = E * F
     *
     * r10 = i, r11 = k, rdx = j
     * r8  = current G row
     * r9  = current E row
     * rcx = current F row
     * rsi = nl rounded down to a multiple of four
     */
.L_g_start:
    xorl    %r10d, %r10d
.L_g_outer:
    cmpq    -8(%rbp), %r10
    jge     .L_done

    movq    %r10, %rax
    imulq   -32(%rbp), %rax
    movq    -96(%rbp), %r8
    leaq    (%r8,%rax,8), %r8

    /* Zero the current G row. */
    movq    %r8, %rdi
    movq    -32(%rbp), %rcx
    xorl    %eax, %eax
    rep stosq

    movq    %r10, %rax
    imulq   -16(%rbp), %rax
    movq    -48(%rbp), %r9
    leaq    (%r9,%rax,8), %r9

    movq    -32(%rbp), %rsi
    andq    $-4, %rsi

    xorl    %r11d, %r11d
.L_g_k:
    cmpq    -16(%rbp), %r11
    jge     .L_g_next_i

    movq    %r11, %rax
    imulq   -32(%rbp), %rax
    movq    -72(%rbp), %rcx
    leaq    (%rcx,%rax,8), %rcx

    vbroadcastsd (%r9,%r11,8), %ymm0
    xorl    %edx, %edx

.L_g_vector:
    cmpq    %rsi, %rdx
    jge     .L_g_tail

    vmovupd (%r8,%rdx,8), %ymm2
    vmulpd  (%rcx,%rdx,8), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rdx,8)

    addq    $4, %rdx
    jmp     .L_g_vector

.L_g_tail:
    cmpq    -32(%rbp), %rdx
    jge     .L_g_next_k

    vmovsd  (%r8,%rdx,8), %xmm2
    vmulsd  (%rcx,%rdx,8), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rdx,8)

    incq    %rdx
    jmp     .L_g_tail

.L_g_next_k:
    incq    %r11
    jmp     .L_g_k

.L_g_next_i:
    incq    %r10
    jmp     .L_g_outer

.L_done:
    vzeroupper
    leave
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
