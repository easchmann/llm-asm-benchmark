    .text
    .globl gemm
    .type gemm, @function
    .p2align 4
gemm:
    pushq   %rbx

    # rbx = nj rounded down to a multiple of four.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Broadcast beta to all four lanes of ymm5, using AVX only.
    vmovddup    %xmm1, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5

.Lrow_loop:
    # Scale the current C row by beta.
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
    jge     .Lscale_done

    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lscale_scalar

.Lscale_done:
    # For each row i, traversal of B starts again at its first row.
    movq    %r9, %r10
    xorl    %r11d, %r11d

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lnext_row

    # xmm2 = alpha * A[i,k].
    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm2

    # Broadcast that product to all four lanes of ymm2.
    vmovddup    %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    xorl    %eax, %eax

.Lupdate_vector:
    cmpq    %rbx, %rax
    jge     .Lupdate_scalar

    vmovupd (%r10,%rax,8), %ymm3       # B[k,j..j+3]
    vmovupd (%rcx,%rax,8), %ymm4       # C[i,j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm3        # s * B
    vaddpd  %ymm3, %ymm4, %ymm3        # C + s * B
    vmovupd %ymm3, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lupdate_vector

.Lupdate_scalar:
    cmpq    %rsi, %rax
    jge     .Lk_done

    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm3
    vmovsd  (%rcx,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lupdate_scalar

.Lk_done:
    leaq    (%r10,%rsi,8), %r10         # Next row of B.
    incq    %r11
    jmp     .Lk_loop

.Lnext_row:
    leaq    (%rcx,%rsi,8), %rcx         # Next row of C.
    leaq    (%r8,%rdx,8), %r8           # Next row of A.
    decq    %rdi
    jnz     .Lrow_loop

    popq    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
