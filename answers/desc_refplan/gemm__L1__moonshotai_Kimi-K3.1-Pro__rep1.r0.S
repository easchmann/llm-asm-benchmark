    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx

    # rbx = nj rounded down to a multiple of four.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # ymm5 = [beta, beta, beta, beta].
    vbroadcastsd %xmm1, %ymm5

.Lrow_loop:
    # Scale the current row of C by beta.
    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Lscale_tail

.Lscale_vector_loop:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lscale_vector_loop

.Lscale_tail:
    cmpq    %rsi, %rax
    jae     .Lscale_done

.Lscale_scalar_loop:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lscale_scalar_loop

.Lscale_done:
    # r11 = k, r10 = pointer to row k of B.
    xorl    %r11d, %r11d
    movq    %r9, %r10

.Lk_loop:
    # xmm2 = alpha * A[i][k], then broadcast it to ymm2.
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Lupdate_tail

.Lupdate_vector_loop:
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lupdate_vector_loop

.Lupdate_tail:
    cmpq    %rsi, %rax
    jae     .Lk_advance

.Lupdate_scalar_loop:
    vmulsd  (%r10,%rax,8), %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lupdate_scalar_loop

.Lk_advance:
    incq    %r11
    leaq    (%r10,%rsi,8), %r10
    cmpq    %rdx, %r11
    jb      .Lk_loop

    # Advance to the next rows of C and A.
    leaq    (%rcx,%rsi,8), %rcx
    leaq    (%r8,%rdx,8), %r8
    decq    %rdi
    jnz     .Lrow_loop

    popq    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
