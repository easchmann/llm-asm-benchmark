    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx

    # rbx = nj rounded down to a multiple of four.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Keep a four-lane copy of beta; xmm0 and xmm1 retain alpha and beta.
    vbroadcastsd %xmm1, %ymm5

    testq   %rdi, %rdi
    jle     .Lgemm_done

.Lgemm_row_loop:
    # Scale the current row of C by beta.
    xorl    %eax, %eax

.Lgemm_scale_vector_test:
    cmpq    %rbx, %rax
    jge     .Lgemm_scale_scalar_test

    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lgemm_scale_vector_test

.Lgemm_scale_scalar_test:
    cmpq    %rsi, %rax
    jge     .Lgemm_init_k

    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lgemm_scale_scalar_test

.Lgemm_init_k:
    # B traverses its rows again for every row of C and A.
    movq    %r9, %r10
    xorl    %r11d, %r11d

    testq   %rdx, %rdx
    jle     .Lgemm_row_done

.Lgemm_k_loop:
    # xmm2 = alpha * A[i][k], then broadcast it to all four lanes.
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax

.Lgemm_update_vector_test:
    cmpq    %rbx, %rax
    jge     .Lgemm_update_scalar_test

    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lgemm_update_vector_test

.Lgemm_update_scalar_test:
    cmpq    %rsi, %rax
    jge     .Lgemm_k_done

    # The low lane of xmm2 still contains alpha * A[i][k].
    vmulsd  (%r10,%rax,8), %xmm2, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lgemm_update_scalar_test

.Lgemm_k_done:
    # Advance to row k+1 of B.
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdx, %r11
    jl      .Lgemm_k_loop

.Lgemm_row_done:
    # Advance to the next rows of C and A.
    leaq    (%rcx,%rsi,8), %rcx
    leaq    (%r8,%rdx,8), %r8

    decq    %rdi
    jnz     .Lgemm_row_loop

.Lgemm_done:
    vzeroupper
    popq    %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
