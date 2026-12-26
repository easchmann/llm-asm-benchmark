    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx

    # rbx = nj rounded down to a multiple of four.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Keep a four-lane copy of beta for scaling C.
    vbroadcastsd %xmm1, %ymm5

.Lrow_loop:
    # Scale the current row of C by beta.
    xorl    %eax, %eax

.Lscale_vector_loop:
    cmpq    %rbx, %rax
    jge     .Lscale_scalar_loop

    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lscale_vector_loop

.Lscale_scalar_loop:
    cmpq    %rsi, %rax
    jge     .Lk_setup

    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lscale_scalar_loop

.Lk_setup:
    xorl    %r11d, %r11d          # k = 0
    movq    %r9, %r10             # r10 = &B[0][0]

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lrow_done

    # xmm2 = alpha * A[i][k], then broadcast it to all four lanes.
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax            # j = 0

.Lproduct_vector_loop:
    cmpq    %rbx, %rax
    jge     .Lproduct_scalar_loop

    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lproduct_vector_loop

.Lproduct_scalar_loop:
    cmpq    %rsi, %rax
    jge     .Lk_done

    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lproduct_scalar_loop

.Lk_done:
    # Advance to the next row of B and the next k.
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    jmp     .Lk_loop

.Lrow_done:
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
