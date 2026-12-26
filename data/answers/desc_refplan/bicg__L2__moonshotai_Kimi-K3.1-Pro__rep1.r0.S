    .text
    .globl bicg
    .type bicg, @function
bicg:
    /* The seventh argument, r, is passed on the stack. */
    movq    8(%rsp), %r10

    /* r11 = m rounded down to a multiple of four. */
    movq    %rdi, %r11
    andq    $-4, %r11

    /* Clear s before accumulating A^T r. */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

    cmpq    %r11, %rax
    jge     .Lclear_tail_test
.Lclear_vectors:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Lclear_vectors

.Lclear_tail_test:
    cmpq    %rdi, %rax
    jge     .Lrow_loop
.Lclear_tail:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lclear_tail

    /* Process one row of A per iteration. */
.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2       /* Four-lane dot-product accumulator. */
    vbroadcastsd (%r10), %ymm3       /* r[i] in every lane. */
    xorl    %eax, %eax

    cmpq    %r11, %rax
    jge     .Lreduce_dot
.Lrow_vectors:
    vmovupd (%rdx,%rax,8), %ymm4     /* A[i][j..j+3] */
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)

    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Lrow_vectors

.Lreduce_dot:
    /* Reduce the four double-precision lanes to xmm2[0]. */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    cmpq    %rdi, %rax
    jge     .Lstore_q
.Lrow_tail:
    vmovsd  (%rdx,%rax,8), %xmm4
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow_tail

.Lstore_q:
    vmovsd  %xmm2, (%r8)

    /* Advance A by one row and r/q by one element. */
    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %r10
    addq    $8, %r8
    decq    %rsi
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
