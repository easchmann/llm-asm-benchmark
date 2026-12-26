.text
.globl gemm
.type gemm, @function
gemm:
    pushq   %rbx

    # rbx = nj rounded down to a multiple of four.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Broadcast beta for the vectorized row scaling.
    vbroadcastsd %xmm1, %ymm5

.Lgemm_row_loop:
    # Scale the current C row by beta.
    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Lgemm_scale_tail_test

.Lgemm_scale_vector_loop:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lgemm_scale_vector_loop

.Lgemm_scale_tail_test:
    cmpq    %rsi, %rax
    jge     .Lgemm_scale_done

.Lgemm_scale_scalar_loop:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lgemm_scale_scalar_loop

.Lgemm_scale_done:
    # Start the k loop with B pointing to its first row.
    movq    %r9, %r10
    xorl    %r11d, %r11d

.Lgemm_k_loop:
    # xmm2/ymm2 = broadcast(alpha * A[i][k]).
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax
    testq   %rbx, %rbx
    jz      .Lgemm_update_tail_test

.Lgemm_update_vector_loop:
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lgemm_update_vector_loop

.Lgemm_update_tail_test:
    cmpq    %rsi, %rax
    jge     .Lgemm_k_next

.Lgemm_update_scalar_loop:
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm3
    vmovsd  (%rcx,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lgemm_update_scalar_loop

.Lgemm_k_next:
    # Advance to the next row of B.
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdx, %r11
    jl      .Lgemm_k_loop

    # Advance to the next rows of C and A.
    leaq    (%rcx,%rsi,8), %rcx
    leaq    (%r8,%rdx,8), %r8
    decq    %rdi
    jnz     .Lgemm_row_loop

    popq    %rbx
    vzeroupper
    ret

.size gemm, .-gemm
.section .note.GNU-stack,"",@progbits
