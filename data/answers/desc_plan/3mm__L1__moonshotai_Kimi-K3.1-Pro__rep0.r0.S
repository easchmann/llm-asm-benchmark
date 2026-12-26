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
    subq    $56, %rsp

    /* Save incoming dimensions and E before reusing their registers. */
    movq    %rdi, -48(%rbp)       /* ni */
    movq    %rsi, -56(%rbp)       /* nj */
    movq    %rdx, -64(%rbp)       /* nk */
    movq    %rcx, -72(%rbp)       /* nl */
    movq    %r8,  -80(%rbp)       /* nm */
    movq    %r9,  -88(%rbp)       /* E */

    /*
     * Stage 1: E = A * B
     * M = ni, N = nj, K = nk
     */
    movq    -48(%rbp), %r15       /* rows remaining */
    movq    16(%rbp), %r12        /* current A row */
    movq    -88(%rbp), %rbx       /* current E row */
    movq    24(%rbp), %r13        /* B base */
    movq    -56(%rbp), %r11       /* N = nj */
    movq    %r11, %r14
    salq    $3, %r14              /* B/E row pitch */
    movq    -64(%rbp), %r10
    salq    $3, %r10              /* A row pitch and scan size */
    movq    %r11, %r8
    andq    $-4, %r8              /* N rounded down to a multiple of 4 */

.Lstage1_row:
    xorl    %esi, %esi            /* j = 0 */
    movq    %rbx, %r9             /* output store cursor */

.Lstage1_vector_test:
    cmpq    %r8, %rsi
    jae     .Lstage1_tail_test

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rax
    leaq    (%r12,%r10,1), %rdx
    leaq    (%r13,%rsi,8), %rcx

.Lstage1_reduce_vector:
    vbroadcastsd (%rax), %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $8, %rax
    addq    %r14, %rcx
    cmpq    %rdx, %rax
    jb      .Lstage1_reduce_vector

    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    addq    $4, %rsi
    jmp     .Lstage1_vector_test

.Lstage1_tail_test:
    cmpq    %r11, %rsi
    jae     .Lstage1_row_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r12, %rax
    leaq    (%r12,%r10,1), %rdx
    leaq    (%r13,%rsi,8), %rcx

.Lstage1_reduce_scalar:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    addq    %r14, %rcx
    cmpq    %rdx, %rax
    jb      .Lstage1_reduce_scalar

    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    addq    $1, %rsi
    jmp     .Lstage1_tail_test

.Lstage1_row_done:
    addq    %r10, %r12
    addq    %r14, %rbx
    decq    %r15
    jnz     .Lstage1_row

    /*
     * Stage 2: F = C * D
     * M = nj, N = nl, K = nm
     */
    movq    -56(%rbp), %r15
    movq    40(%rbp), %r12        /* current C row */
    movq    32(%rbp), %rbx        /* current F row */
    movq    48(%rbp), %r13        /* D base */
    movq    -72(%rbp), %r11       /* N = nl */
    movq    %r11, %r14
    salq    $3, %r14              /* D/F row pitch */
    movq    -80(%rbp), %r10
    salq    $3, %r10              /* C row pitch and scan size */
    movq    %r11, %r8
    andq    $-4, %r8

.Lstage2_row:
    xorl    %esi, %esi
    movq    %rbx, %r9

.Lstage2_vector_test:
    cmpq    %r8, %rsi
    jae     .Lstage2_tail_test

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rax
    leaq    (%r12,%r10,1), %rdx
    leaq    (%r13,%rsi,8), %rcx

.Lstage2_reduce_vector:
    vbroadcastsd (%rax), %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $8, %rax
    addq    %r14, %rcx
    cmpq    %rdx, %rax
    jb      .Lstage2_reduce_vector

    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    addq    $4, %rsi
    jmp     .Lstage2_vector_test

.Lstage2_tail_test:
    cmpq    %r11, %rsi
    jae     .Lstage2_row_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r12, %rax
    leaq    (%r12,%r10,1), %rdx
    leaq    (%r13,%rsi,8), %rcx

.Lstage2_reduce_scalar:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    addq    %r14, %rcx
    cmpq    %rdx, %rax
    jb      .Lstage2_reduce_scalar

    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    addq    $1, %rsi
    jmp     .Lstage2_tail_test

.Lstage2_row_done:
    addq    %r10, %r12
    addq    %r14, %rbx
    decq    %r15
    jnz     .Lstage2_row

    /*
     * Stage 3: G = E * F
     * M = ni, N = nl, K = nj
     */
    movq    -48(%rbp), %r15
    movq    -88(%rbp), %r12       /* current E row */
    movq    56(%rbp), %rbx        /* current G row */
    movq    32(%rbp), %r13        /* F base */
    movq    -72(%rbp), %r11       /* N = nl */
    movq    %r11, %r14
    salq    $3, %r14              /* F/G row pitch */
    movq    -56(%rbp), %r10
    salq    $3, %r10              /* E row pitch and scan size */
    movq    %r11, %r8
    andq    $-4, %r8

.Lstage3_row:
    xorl    %esi, %esi
    movq    %rbx, %r9

.Lstage3_vector_test:
    cmpq    %r8, %rsi
    jae     .Lstage3_tail_test

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rax
    leaq    (%r12,%r10,1), %rdx
    leaq    (%r13,%rsi,8), %rcx

.Lstage3_reduce_vector:
    vbroadcastsd (%rax), %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $8, %rax
    addq    %r14, %rcx
    cmpq    %rdx, %rax
    jb      .Lstage3_reduce_vector

    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    addq    $4, %rsi
    jmp     .Lstage3_vector_test

.Lstage3_tail_test:
    cmpq    %r11, %rsi
    jae     .Lstage3_row_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r12, %rax
    leaq    (%r12,%r10,1), %rdx
    leaq    (%r13,%rsi,8), %rcx

.Lstage3_reduce_scalar:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    addq    %r14, %rcx
    cmpq    %rdx, %rax
    jb      .Lstage3_reduce_scalar

    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    addq    $1, %rsi
    jmp     .Lstage3_tail_test

.Lstage3_row_done:
    addq    %r10, %r12
    addq    %r14, %rbx
    decq    %r15
    jnz     .Lstage3_row

    vzeroupper
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
