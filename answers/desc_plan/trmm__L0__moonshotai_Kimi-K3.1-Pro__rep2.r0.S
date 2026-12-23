    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve n and compute n4 = 4 * floor(n / 4).
    movq    %rsi, %r12
    movq    %r12, %r13
    andq    $-4, %r13

    # Byte strides for A and B.
    movq    %rdi, %r14
    shlq    $3, %r14              # 8*m
    movq    %r12, %r15
    shlq    $3, %r15              # 8*n

    # Current diagonal element of A and current output row of B.
    movq    %rdx, %rbx
    movq    %rcx, %rbp

    # Keep scalar alpha in xmm0 and make its four-wide copy in ymm1.
    vbroadcastsd %xmm0, %ymm1

.Lrow_loop:
    # rows_left is in rdi; this row has rows_left-1 source rows.
    leaq    -1(%rdi), %rsi
    xorl    %edx, %edx            # j = 0

.Lvector_test:
    cmpq    %r13, %rdx
    jae     .Lscalar_test

    # Address of B[i][j], and initialize the accumulator from it.
    leaq    (%rbp,%rdx,8), %rax
    vmovupd (%rax), %ymm2

    testq   %rsi, %rsi
    je      .Lvector_scale

    movq    %rsi, %r8
    leaq    (%rbx,%r14), %r9      # A[(i+1)*m+i]
    leaq    (%rax,%r15), %r10     # B[(i+1)*n+j]

.Lvector_k_loop:
    vbroadcastsd (%r9), %ymm3
    vmovupd (%r10), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    addq    %r14, %r9
    addq    %r15, %r10
    decq    %r8
    jne     .Lvector_k_loop

.Lvector_scale:
    vmulpd  %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rax)

    addq    $4, %rdx
    jmp     .Lvector_test

.Lscalar_test:
    cmpq    %r12, %rdx
    jae     .Lrow_done

    leaq    (%rbp,%rdx,8), %rax
    vmovsd  (%rax), %xmm2

    testq   %rsi, %rsi
    je      .Lscalar_scale

    movq    %rsi, %r8
    leaq    (%rbx,%r14), %r9
    leaq    (%rax,%r15), %r10

.Lscalar_k_loop:
    vmovsd  (%r9), %xmm3
    vmovsd  (%r10), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    addq    %r14, %r9
    addq    %r15, %r10
    decq    %r8
    jne     .Lscalar_k_loop

.Lscalar_scale:
    vmulsd  %xmm2, %xmm0, %xmm2
    vmovsd  %xmm2, (%rax)

    incq    %rdx
    jmp     .Lscalar_test

.Lrow_done:
    addq    %r15, %rbp            # Next row of B.
    leaq    8(%rbx,%r14), %rbx    # Next diagonal element of A.
    decq    %rdi
    jne     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
