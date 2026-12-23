    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx

    # rbx = number of columns handled by the four-wide vector loops.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Keep scalar alpha and beta in xmm0 and xmm1; ymm5 holds beta vector.
    vbroadcastsd %xmm1, %ymm5

.Lrow_loop:
    # Scale the current C row by beta.
    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Lscale_scalar_test

.Lscale_vector:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lscale_vector

.Lscale_scalar_test:
    cmpq    %rsi, %rax
    jae     .Lscale_done

.Lscale_scalar:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lscale_scalar

.Lscale_done:
    # Accumulate alpha * A[i][k] * B[k][j] for increasing k.
    xorl    %r11d, %r11d
    movq    %r9, %r10
    testq   %rdx, %rdx
    jz      .Lrow_done

.Lk_loop:
    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Lk_scalar_test

.Lk_vector:
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lk_vector

.Lk_scalar_test:
    cmpq    %rsi, %rax
    jae     .Lk_done

.Lk_scalar:
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rcx,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lk_scalar

.Lk_done:
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdx, %r11
    jb      .Lk_loop

.Lrow_done:
    # Advance to the next rows of C and A.
    leaq    (%rcx,%rsi,8), %rcx
    leaq    (%r8,%rdx,8), %r8
    decq    %rdi
    jnz     .Lrow_loop

    vzeroupper
    popq    %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
