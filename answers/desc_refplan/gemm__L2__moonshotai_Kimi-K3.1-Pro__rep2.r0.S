    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq %rbx

    # rbx = number of columns handled by the four-wide vector loops.
    movq %rsi, %rbx
    andq $-4, %rbx

    # Keep a four-lane copy of beta for row scaling.
    vbroadcastsd %xmm1, %ymm5

.Lrow_loop:
    # Scale the current row of C by beta.
    xorl %eax, %eax
    testq %rbx, %rbx
    je .Lscale_tail_test

.Lscale_vector_loop:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jb .Lscale_vector_loop

.Lscale_tail_test:
    cmpq %rsi, %rax
    jae .Lscale_done

.Lscale_scalar_loop:
    vmovsd (%rcx,%rax,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jb .Lscale_scalar_loop

.Lscale_done:
    # Accumulate alpha * A[i][k] * B[k][j] for k = 0, ..., nk-1.
    xorl %r11d, %r11d
    movq %r9, %r10

.Lk_loop:
    vmovsd (%r8,%r11,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl %eax, %eax
    testq %rbx, %rbx
    je .Lproduct_tail_test

.Lproduct_vector_loop:
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jb .Lproduct_vector_loop

.Lproduct_tail_test:
    cmpq %rsi, %rax
    jae .Lproduct_done

.Lproduct_scalar_loop:
    vmovsd (%r10,%rax,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vmovsd (%rcx,%rax,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jb .Lproduct_scalar_loop

.Lproduct_done:
    incq %r11
    leaq (%r10,%rsi,8), %r10
    cmpq %rdx, %r11
    jb .Lk_loop

    # Advance to the next rows of C and A.
    leaq (%rcx,%rsi,8), %rcx
    leaq (%r8,%rdx,8), %r8
    decq %rdi
    jnz .Lrow_loop

    vzeroupper
    popq %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
