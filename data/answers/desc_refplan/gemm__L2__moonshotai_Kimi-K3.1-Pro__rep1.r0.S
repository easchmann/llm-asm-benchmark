    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx

    # rbx = number of columns handled by the four-wide vector loops.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Keep scalar alpha and beta in xmm0 and xmm1, and broadcast beta.
    vbroadcastsd %xmm1, %ymm5

    testq   %rdi, %rdi
    jle     .Ldone

.Lrow_loop:
    # Scale the current row of C by beta.
    xorl    %eax, %eax

.Lscale_vector_loop:
    cmpq    %rbx, %rax
    jae     .Lscale_scalar_loop

    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lscale_vector_loop

.Lscale_scalar_loop:
    cmpq    %rsi, %rax
    jae     .Linitialize_k

    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lscale_scalar_loop

.Linitialize_k:
    xorl    %r11d, %r11d
    movq    %r9, %r10

.Lk_loop:
    cmpq    %rdx, %r11
    jae     .Lnext_row

    # s = alpha * A[i][k], broadcast to all four lanes.
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax

.Lproduct_vector_loop:
    cmpq    %rbx, %rax
    jae     .Lproduct_scalar_loop

    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lproduct_vector_loop

.Lproduct_scalar_loop:
    cmpq    %rsi, %rax
    jae     .Lnext_k

    vmulsd  (%r10,%rax,8), %xmm2, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lproduct_scalar_loop

.Lnext_k:
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    jmp     .Lk_loop

.Lnext_row:
    leaq    (%rcx,%rsi,8), %rcx
    leaq    (%r8,%rdx,8), %r8
    decq    %rdi
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
