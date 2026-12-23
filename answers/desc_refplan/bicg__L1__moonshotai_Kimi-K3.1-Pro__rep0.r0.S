    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    # The seventh argument, r, is on the stack.
    movq    8(%rsp), %r10

    # r11 = m rounded down to a multiple of four.
    movq    %rdi, %r11
    andq    $-4, %r11

    # Clear s[0..m-1].
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax

.Lclear_vector_loop:
    cmpq    %r11, %rax
    jge     .Lclear_scalar_loop
    vmovupd %ymm2, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_vector_loop

.Lclear_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lrow_loop
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_scalar_loop

.Lrow_loop:
    # ymm2 accumulates A[i][j] * p[j]; ymm3 holds r[i] in every lane.
    vxorpd  %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r10), %ymm3
    xorl    %eax, %eax

.Lrow_vector_loop:
    cmpq    %r11, %rax
    jge     .Lreduce_dot_product

    # Load four elements of the current row.
    vmovupd (%rdx,%rax,8), %ymm0

    # Accumulate four lanes of the dot product.
    vmovupd (%r9,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2

    # s[j..j+3] += r[i] * A[i][j..j+3].
    vmulpd  %ymm3, %ymm0, %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vector_loop

.Lreduce_dot_product:
    # Add the high and low 128-bit halves, then the two remaining lanes.
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

.Lrow_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lrow_finished

    # Keep A[i][j] in xmm1 for both computations.
    vmovsd  (%rdx,%rax,8), %xmm0
    vmovapd %xmm0, %xmm1

    # Scalar dot-product tail.
    vmulsd  (%r9,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

    # Scalar s tail.
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lrow_scalar_loop

.Lrow_finished:
    vmovsd  %xmm2, (%r8)

    # Advance to the next row and its corresponding r and q elements.
    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %r10
    addq    $8, %r8
    decq    %rsi
    jnz     .Lrow_loop

    vzeroupper
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
