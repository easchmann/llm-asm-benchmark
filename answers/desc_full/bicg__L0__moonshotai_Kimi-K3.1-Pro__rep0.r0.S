    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    /* The seventh argument, r, is passed on the stack. */
    movq    8(%rsp), %r10
    pushq   %r12

    /* r11 = m rounded down to 4, r12 = m rounded down to 16. */
    movq    %rdi, %r11
    andq    $-4, %r11
    movq    %rdi, %r12
    andq    $-16, %r12

    /* Initialize s[0:m] to zero. */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lbicg_init_vector:
    cmpq    %r11, %rax
    jge     .Lbicg_init_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lbicg_init_vector

.Lbicg_init_scalar:
    cmpq    %rdi, %rax
    jge     .Lbicg_init_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lbicg_init_scalar

.Lbicg_init_done:
    testq   %rsi, %rsi
    jle     .Lbicg_done

    /*
     * Loop over rows.  rdx advances through A, r10 through r,
     * and r8 through q.  rsi is the number of rows remaining.
     */
.Lbicg_row_loop:
    vbroadcastsd (%r10), %ymm3       /* r[i] in all four lanes */
    addq    $8, %r10

    /* Four independent partial sums for q[i], plus a scalar tail sum. */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %xmm4, %xmm4, %xmm4
    xorl    %eax, %eax               /* j */

    /* Process sixteen elements per iteration. */
.Lbicg_block16_loop:
    cmpq    %r12, %rax
    jge     .Lbicg_vector_loop

    vmovupd 0(%rdx), %ymm1
    vmovupd 0(%r9,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd 0(%rcx,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, 0(%rcx,%rax,8)

    vmovupd 32(%rdx), %ymm1
    vmovupd 32(%r9,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd 32(%rcx,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, 32(%rcx,%rax,8)

    vmovupd 64(%rdx), %ymm1
    vmovupd 64(%r9,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd 64(%rcx,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, 64(%rcx,%rax,8)

    vmovupd 96(%rdx), %ymm1
    vmovupd 96(%r9,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm7, %ymm7
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd 96(%rcx,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, 96(%rcx,%rax,8)

    addq    $128, %rdx
    addq    $16, %rax
    jmp     .Lbicg_block16_loop

    /* Process the remaining complete groups of four elements. */
.Lbicg_vector_loop:
    cmpq    %r11, %rax
    jge     .Lbicg_scalar_loop

    vmovupd (%rdx), %ymm1
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%rcx,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)

    addq    $32, %rdx
    addq    $4, %rax
    jmp     .Lbicg_vector_loop

    /* Handle the final zero to three elements. */
.Lbicg_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lbicg_row_finish

    vmovsd  (%rdx), %xmm1
    vmulsd  (%r9,%rax,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)

    addq    $8, %rdx
    incq    %rax
    jmp     .Lbicg_scalar_loop

.Lbicg_row_finish:
    /* Combine the four vector accumulators. */
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    /* Horizontal reduction of the four double-precision lanes. */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Add the scalar-tail contribution and store q[i]. */
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8

    decq    %rsi
    jnz     .Lbicg_row_loop

.Lbicg_done:
    vzeroupper
    popq    %r12
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
