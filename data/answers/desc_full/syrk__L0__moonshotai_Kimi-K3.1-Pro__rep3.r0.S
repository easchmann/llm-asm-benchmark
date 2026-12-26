    .text
    .p2align 4
    .globl syrk
    .type syrk, @function
syrk:
    /*
     * Arguments:
     *   rdi = n, rsi = m, rdx = C, rcx = A
     *   xmm0 = alpha, xmm1 = beta
     *
     * r8  = i
     * r9  = pointer to C row i
     * r10 = pointer to A row i
     * r11 = j
     * r12 = i + 1 (number of lower-triangle elements in the row)
     * r13 = vector endpoint during scaling, then k
     * r14 = pointer to A[j*m+k]
     * r15 = m * sizeof(double)
     */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r15
    shlq    $3, %r15

    vbroadcastsd %xmm1, %ymm2
    xorl    %r8d, %r8d

.Lrow_loop:
    /* Form pointers to row i of C and row i of A. */
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rdx,%rax,8), %r9

    movq    %r8, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r10

    /* Scale C[i*n+j] by beta for 0 <= j <= i. */
    leaq    1(%r8), %r12
    movq    %r12, %r13
    andq    $-4, %r13
    xorl    %r11d, %r11d

.Lscale_vector_test:
    cmpq    %r13, %r11
    jae     .Lscale_scalar_test

    vmovupd (%r9,%r11,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r9,%r11,8)

    addq    $4, %r11
    jmp     .Lscale_vector_test

.Lscale_scalar_test:
    cmpq    %r12, %r11
    jae     .Lscale_done

    vmovsd  (%r9,%r11,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)

    incq    %r11
    jmp     .Lscale_scalar_test

.Lscale_done:
    xorl    %r13d, %r13d

.Lk_loop_test:
    cmpq    %rsi, %r13
    jae     .Lrow_done

    /* t = alpha * A[i*m+k]. */
    vmovsd  (%r10,%r13,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3

    /* Start with A[0*m+k], then advance by one A row per j. */
    leaq    (%rcx,%r13,8), %r14
    xorl    %r11d, %r11d

.Lj_loop:
    vmovsd  (%r14), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4

    vmovsd  (%r9,%r11,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9,%r11,8)

    incq    %r11
    addq    %r15, %r14
    cmpq    %r12, %r11
    jb      .Lj_loop

    incq    %r13
    jmp     .Lk_loop_test

.Lrow_done:
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
