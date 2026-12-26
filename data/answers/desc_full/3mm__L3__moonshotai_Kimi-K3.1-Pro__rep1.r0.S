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
    subq    $104, %rsp
    cld

    /* Local arguments. */
    movq    %rdi, -48(%rbp)       /* ni */
    movq    %rsi, -56(%rbp)       /* nj */
    movq    %rdx, -64(%rbp)       /* nk */
    movq    %rcx, -72(%rbp)       /* nl */
    movq    %r8,  -80(%rbp)       /* nm */
    movq    %r9,  -88(%rbp)       /* E */

    movq    16(%rbp), %rax
    movq    %rax, -96(%rbp)       /* A */
    movq    24(%rbp), %rax
    movq    %rax, -104(%rbp)      /* B */
    movq    32(%rbp), %rax
    movq    %rax, -112(%rbp)      /* F */
    movq    40(%rbp), %rax
    movq    %rax, -120(%rbp)      /* C */
    movq    48(%rbp), %rax
    movq    %rax, -128(%rbp)      /* D */
    movq    56(%rbp), %rax
    movq    %rax, -136(%rbp)      /* G */

    /* Zero E, F, and G. */
    movq    -88(%rbp), %rdi
    movq    -48(%rbp), %rcx
    imulq   -56(%rbp), %rcx
    xorl    %eax, %eax
    rep stosq

    movq    -112(%rbp), %rdi
    movq    -56(%rbp), %rcx
    imulq   -72(%rbp), %rcx
    xorl    %eax, %eax
    rep stosq

    movq    -136(%rbp), %rdi
    movq    -48(%rbp), %rcx
    imulq   -72(%rbp), %rcx
    xorl    %eax, %eax
    rep stosq

    /*
     * E = A * B
     *
     * r12 = current A row
     * r13 = current E row
     * r14 = rows remaining
     * rdx = nj * sizeof(double)
     */
    movq    -96(%rbp), %r12
    movq    -88(%rbp), %r13
    movq    -48(%rbp), %r14
    movq    -56(%rbp), %rdx
    shlq    $3, %rdx

.Lmm3_e_row:
    movq    -64(%rbp), %r11       /* nk iterations */
    movq    -104(%rbp), %r10      /* current B row */
    movq    %r12, %r9             /* current element of A row */

.Lmm3_e_k:
    vbroadcastsd (%r9), %ymm0
    movq    %r13, %r8             /* E output cursor */
    movq    %r10, %rsi            /* B input cursor */
    movq    -56(%rbp), %rcx       /* nj columns remaining */

    cmpq    $4, %rcx
    jb      .Lmm3_e_tail

.Lmm3_e_vector:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    addq    $32, %rsi
    addq    $32, %r8
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lmm3_e_vector

.Lmm3_e_tail:
    testq   %rcx, %rcx
    jz      .Lmm3_e_next_k

.Lmm3_e_scalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)
    addq    $8, %rsi
    addq    $8, %r8
    decq    %rcx
    jnz     .Lmm3_e_scalar

.Lmm3_e_next_k:
    addq    $8, %r9
    addq    %rdx, %r10
    decq    %r11
    jnz     .Lmm3_e_k

    movq    %r9, %r12
    addq    %rdx, %r13
    decq    %r14
    jnz     .Lmm3_e_row

    /*
     * F = C * D
     *
     * r12 = current C row
     * r13 = current F row
     * r14 = nj rows remaining
     * rdx = nl * sizeof(double)
     */
    movq    -120(%rbp), %r12
    movq    -112(%rbp), %r13
    movq    -56(%rbp), %r14
    movq    -72(%rbp), %rdx
    shlq    $3, %rdx

.Lmm3_f_row:
    movq    -80(%rbp), %r11       /* nm iterations */
    movq    -128(%rbp), %r10      /* current D row */
    movq    %r12, %r9             /* current element of C row */

.Lmm3_f_m:
    vbroadcastsd (%r9), %ymm0
    movq    %r13, %r8
    movq    %r10, %rsi
    movq    -72(%rbp), %rcx       /* nl columns remaining */

    cmpq    $4, %rcx
    jb      .Lmm3_f_tail

.Lmm3_f_vector:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    addq    $32, %rsi
    addq    $32, %r8
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lmm3_f_vector

.Lmm3_f_tail:
    testq   %rcx, %rcx
    jz      .Lmm3_f_next_m

.Lmm3_f_scalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)
    addq    $8, %rsi
    addq    $8, %r8
    decq    %rcx
    jnz     .Lmm3_f_scalar

.Lmm3_f_next_m:
    addq    $8, %r9
    addq    %rdx, %r10
    decq    %r11
    jnz     .Lmm3_f_m

    movq    %r9, %r12
    addq    %rdx, %r13
    decq    %r14
    jnz     .Lmm3_f_row

    /*
     * G = E * F
     *
     * r12 = current E row
     * r13 = current G row
     * r14 = ni rows remaining
     * rdx = nl * sizeof(double)
     */
    movq    -88(%rbp), %r12
    movq    -136(%rbp), %r13
    movq    -48(%rbp), %r14
    movq    -72(%rbp), %rdx
    shlq    $3, %rdx

.Lmm3_g_row:
    movq    -56(%rbp), %r11       /* nj iterations */
    movq    -112(%rbp), %r10      /* current F row */
    movq    %r12, %r9             /* current element of E row */

.Lmm3_g_j:
    vbroadcastsd (%r9), %ymm0
    movq    %r13, %r8
    movq    %r10, %rsi
    movq    -72(%rbp), %rcx       /* nl columns remaining */

    cmpq    $4, %rcx
    jb      .Lmm3_g_tail

.Lmm3_g_vector:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    addq    $32, %rsi
    addq    $32, %r8
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lmm3_g_vector

.Lmm3_g_tail:
    testq   %rcx, %rcx
    jz      .Lmm3_g_next_j

.Lmm3_g_scalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)
    addq    $8, %rsi
    addq    $8, %r8
    decq    %rcx
    jnz     .Lmm3_g_scalar

.Lmm3_g_next_j:
    addq    $8, %r9
    addq    %rdx, %r10
    decq    %r11
    jnz     .Lmm3_g_j

    movq    %r9, %r12
    addq    %rdx, %r13
    decq    %r14
    jnz     .Lmm3_g_row

    vzeroupper
    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
