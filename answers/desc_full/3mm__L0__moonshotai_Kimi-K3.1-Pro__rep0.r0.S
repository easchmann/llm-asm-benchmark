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
    subq    $96, %rsp

    /* Save arguments. */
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

    /*
     * E = A * B
     *
     * r12 = rows remaining
     * r13 = inner dimension
     * r14 = number of output columns
     * r15 = current output row
     * rbx = current left-hand input row
     * r8  = base of right-hand input
     */
    movq    -48(%rbp), %r12
    movq    -64(%rbp), %r13
    movq    -56(%rbp), %r14
    movq    -88(%rbp), %r15
    movq    -96(%rbp), %rbx
    movq    -104(%rbp), %r8

.LE_row:
    /* Zero the current output row. */
    movq    %r15, %rdi
    movq    %r14, %rcx
    xorl    %eax, %eax
    rep stosq

    movq    %rbx, %r9             /* Current A element */
    movq    %r8, %r10             /* Current B element */
    movq    %r13, %r11            /* k remaining */

.LE_k:
    vbroadcastsd (%r9), %ymm0
    movq    %r15, %rdi
    movq    %r14, %rcx

.LE_vector_test:
    cmpq    $4, %rcx
    jb      .LE_scalar_test

    vmulpd  (%r10), %ymm0, %ymm1
    vaddpd  (%rdi), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rdi
    addq    $32, %r10
    subq    $4, %rcx
    jmp     .LE_vector_test

.LE_scalar_test:
    testq   %rcx, %rcx
    je      .LE_k_done

.LE_scalar:
    vmulsd  (%r10), %xmm0, %xmm1
    vaddsd  (%rdi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)

    addq    $8, %rdi
    addq    $8, %r10
    decq    %rcx
    jne     .LE_scalar

.LE_k_done:
    addq    $8, %r9
    decq    %r11
    jne     .LE_k

    movq    %rdi, %r15            /* Next E row */
    movq    %r9, %rbx             /* Next A row */
    decq    %r12
    jne     .LE_row

    /* F = C * D */
    movq    -56(%rbp), %r12
    movq    -80(%rbp), %r13
    movq    -72(%rbp), %r14
    movq    -112(%rbp), %r15
    movq    -120(%rbp), %rbx
    movq    -128(%rbp), %r8

.LF_row:
    movq    %r15, %rdi
    movq    %r14, %rcx
    xorl    %eax, %eax
    rep stosq

    movq    %rbx, %r9
    movq    %r8, %r10
    movq    %r13, %r11

.LF_k:
    vbroadcastsd (%r9), %ymm0
    movq    %r15, %rdi
    movq    %r14, %rcx

.LF_vector_test:
    cmpq    $4, %rcx
    jb      .LF_scalar_test

    vmulpd  (%r10), %ymm0, %ymm1
    vaddpd  (%rdi), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rdi
    addq    $32, %r10
    subq    $4, %rcx
    jmp     .LF_vector_test

.LF_scalar_test:
    testq   %rcx, %rcx
    je      .LF_k_done

.LF_scalar:
    vmulsd  (%r10), %xmm0, %xmm1
    vaddsd  (%rdi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)

    addq    $8, %rdi
    addq    $8, %r10
    decq    %rcx
    jne     .LF_scalar

.LF_k_done:
    addq    $8, %r9
    decq    %r11
    jne     .LF_k

    movq    %rdi, %r15
    movq    %r9, %rbx
    decq    %r12
    jne     .LF_row

    /* G = E * F */
    movq    -48(%rbp), %r12
    movq    -56(%rbp), %r13
    movq    -72(%rbp), %r14
    movq    -136(%rbp), %r15
    movq    -88(%rbp), %rbx
    movq    -112(%rbp), %r8

.LG_row:
    movq    %r15, %rdi
    movq    %r14, %rcx
    xorl    %eax, %eax
    rep stosq

    movq    %rbx, %r9
    movq    %r8, %r10
    movq    %r13, %r11

.LG_k:
    vbroadcastsd (%r9), %ymm0
    movq    %r15, %rdi
    movq    %r14, %rcx

.LG_vector_test:
    cmpq    $4, %rcx
    jb      .LG_scalar_test

    vmulpd  (%r10), %ymm0, %ymm1
    vaddpd  (%rdi), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rdi
    addq    $32, %r10
    subq    $4, %rcx
    jmp     .LG_vector_test

.LG_scalar_test:
    testq   %rcx, %rcx
    je      .LG_k_done

.LG_scalar:
    vmulsd  (%r10), %xmm0, %xmm1
    vaddsd  (%rdi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)

    addq    $8, %rdi
    addq    $8, %r10
    decq    %rcx
    jne     .LG_scalar

.LG_k_done:
    addq    $8, %r9
    decq    %r11
    jne     .LG_k

    movq    %rdi, %r15
    movq    %r9, %rbx
    decq    %r12
    jne     .LG_row

    vzeroupper

    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
