    .text
    .globl bicg
    .type bicg, @function
    .p2align 4
bicg:
    /* The seventh argument, r, is passed on the stack. */
    movq    8(%rsp), %r10

    /* r11 = m rounded down to a multiple of four. */
    movq    %rdi, %r11
    andq    $-4, %r11

    /* Initialize all elements of s to zero. */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    cmpq    %r11, %rax
    jae     .Linit_tail

.Linit_vector:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Linit_vector

.Linit_tail:
    cmpq    %rdi, %rax
    jae     .Linit_done

.Linit_scalar:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Linit_scalar

.Linit_done:
    testq   %rsi, %rsi
    je      .Ldone

    /*
     * Process one row of A at a time:
     *   q[i] = sum_j A[i,j] * p[j]
     *   s[j] += A[i,j] * r[i]
     *
     * rdx advances through A, r8 through q, and r10 through r.
     */
.Lrow:
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    vbroadcastsd (%r10), %ymm3

    cmpq    %r11, %rax
    jae     .Ldot_reduce

.Lrow_vector:
    vmovupd (%rdx,%rax,8), %ymm1

    /* Accumulate four products into the dot product for q[i]. */
    vmulpd  (%r9,%rax,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* Update four elements of s using the same loaded A elements. */
    vmulpd  %ymm3, %ymm1, %ymm2
    vaddpd  (%rcx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)

    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lrow_vector

.Ldot_reduce:
    /* Horizontally sum the four lanes of the dot-product accumulator. */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %rdi, %rax
    jae     .Lrow_done

.Lrow_scalar:
    vmovsd  (%rdx,%rax,8), %xmm1

    vmulsd  (%r9,%rax,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmulsd  %xmm3, %xmm1, %xmm2
    vaddsd  (%rcx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lrow_scalar

.Lrow_done:
    vmovsd  %xmm0, (%r8)

    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %r8
    addq    $8, %r10
    decq    %rsi
    jne     .Lrow

.Ldone:
    vzeroupper
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
