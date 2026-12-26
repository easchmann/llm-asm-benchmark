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

.Lscale_vector_test:
    cmpq    %rbx, %rax
    jae     .Lscale_scalar_test
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vector_test

.Lscale_scalar_test:
    cmpq    %rsi, %rax
    jae     .Linit_k
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscale_scalar_test

.Linit_k:
    xorl    %r11d, %r11d          # k = 0
    movq    %r9, %r10             # r10 = &B[0][0]

.Lk_test:
    cmpq    %rdx, %r11
    jae     .Lrow_done

    # xmm2 = alpha * A[i][k], then broadcast it to all four lanes.
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax            # j = 0

.Lmultiply_vector_test:
    cmpq    %rbx, %rax
    jae     .Lmultiply_scalar_test
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lmultiply_vector_test

.Lmultiply_scalar_test:
    cmpq    %rsi, %rax
    jae     .Lk_done
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rcx,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lmultiply_scalar_test

.Lk_done:
    incq    %r11
    leaq    (%r10,%rsi,8), %r10  # Advance to the next row of B.
    jmp     .Lk_test

.Lrow_done:
    leaq    (%rcx,%rsi,8), %rcx  # Next row of C.
    leaq    (%r8,%rdx,8), %r8    # Next row of A.
    decq    %rdi
    jnz     .Lrow_loop

    popq    %rbx
    vzeroupper
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
