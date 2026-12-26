    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx

    # rbx = number of columns handled by the four-wide vector loops.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Keep a vector copy of beta; xmm0 and xmm1 retain alpha and beta.
    vbroadcastsd %xmm1, %ymm5

.Lrow_loop:
    # Scale the current row of C by beta.
    xorl    %eax, %eax

.Lscale_vector:
    cmpq    %rbx, %rax
    jge     .Lscale_scalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vector

.Lscale_scalar:
    cmpq    %rsi, %rax
    jge     .Lrow_scaled
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscale_scalar

.Lrow_scaled:
    # Accumulate over k. B starts again at its first row for every row of C.
    xorl    %r11d, %r11d
    movq    %r9, %r10

.Lk_loop:
    # ymm2 = broadcast(alpha * A[i][k]); its low scalar lane is also s.
    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax

.Lproduct_vector:
    cmpq    %rbx, %rax
    jge     .Lproduct_scalar
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lproduct_vector

.Lproduct_scalar:
    cmpq    %rsi, %rax
    jge     .Lnext_k
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rcx,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lproduct_scalar

.Lnext_k:
    incq    %r11
    leaq    (,%rsi,8), %rax
    addq    %rax, %r10
    cmpq    %rdx, %r11
    jl      .Lk_loop

    # Advance to the next rows of C and A.
    leaq    (,%rsi,8), %rax
    addq    %rax, %rcx
    leaq    (,%rdx,8), %rax
    addq    %rax, %r8

    decq    %rdi
    jne     .Lrow_loop

    popq    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
