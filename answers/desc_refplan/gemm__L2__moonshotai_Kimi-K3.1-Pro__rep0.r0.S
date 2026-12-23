    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq %rbx

    # rbx = number of columns handled by the four-wide vector loops.
    movq %rsi, %rbx
    andq $-4, %rbx

    # Broadcast beta to all four lanes of ymm5, using AVX only.
    vmovddup %xmm1, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5

.Lrow_loop:
    # Scale the current C row by beta.
    xorl %eax, %eax

.Lscale_vector_test:
    cmpq %rbx, %rax
    jge .Lscale_scalar_test

    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)

    addq $4, %rax
    jmp .Lscale_vector_test

.Lscale_scalar_test:
    cmpq %rsi, %rax
    jge .Lk_init

    vmovsd (%rcx,%rax,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)

    incq %rax
    jmp .Lscale_scalar_test

.Lk_init:
    xorl %r11d, %r11d          # k = 0
    movq %r9, %r10             # r10 = &B[0][0]

.Lk_test:
    cmpq %rdx, %r11
    jge .Lrow_done

    # xmm2 = alpha * A[i][k].
    vmovsd (%r8,%r11,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2

    # Broadcast that scalar to all four lanes of ymm2.
    vmovddup %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    xorl %eax, %eax            # j = 0

.Lupdate_vector_test:
    cmpq %rbx, %rax
    jge .Lupdate_scalar_test

    vmovupd (%r10,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)

    addq $4, %rax
    jmp .Lupdate_vector_test

.Lupdate_scalar_test:
    cmpq %rsi, %rax
    jge .Lnext_k

    vmovsd (%r10,%rax,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vmovsd (%rcx,%rax,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rax,8)

    incq %rax
    jmp .Lupdate_scalar_test

.Lnext_k:
    incq %r11
    leaq (%r10,%rsi,8), %r10   # Advance to the next row of B.
    jmp .Lk_test

.Lrow_done:
    leaq (%rcx,%rsi,8), %rcx   # Advance to the next row of C.
    leaq (%r8,%rdx,8), %r8     # Advance to the next row of A.
    decq %rdi
    jnz .Lrow_loop

    vzeroupper
    popq %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
