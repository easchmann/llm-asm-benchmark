    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    # r9  = number of rows still to process
    # rdi = A row stride in bytes (8*m)
    # rcx = B row stride in bytes (8*n)
    # r8  = pointer to the current row of B
    # r12 = n rounded down to a multiple of four
    movq    %rdi, %r9
    salq    $3, %rdi
    movq    %rcx, %r8
    movq    %rsi, %rcx
    salq    $3, %rcx
    movq    %rsi, %r12
    andq    $-4, %r12

    # For row zero, the first A element used is A[1][0].
    addq    %rdi, %rdx

    # ymm0 contains alpha in all lanes; xmm0's low lane remains alpha.
    vbroadcastsd %xmm0, %ymm0

.Lrow_loop:
    # There are (rows_remaining - 1) contributions below the diagonal.
    movq    %r9, %r11
    decq    %r11
    jz      .Lscale_row

    # rax  = current A[k][i]
    # r10  = current row k of B, initially row i+1
    movq    %rdx, %rax
    leaq    (%r8,%rcx), %r10

.Lk_loop:
    vbroadcastsd (%rax), %ymm2
    xorl    %ebx, %ebx

.Lk_vector_loop:
    cmpq    %r12, %rbx
    jae     .Lk_scalar_test

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lk_vector_loop

.Lk_scalar_test:
    cmpq    %rsi, %rbx
    jae     .Lk_next

    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lk_scalar_test

.Lk_next:
    addq    %rdi, %rax
    addq    %rcx, %r10
    decq    %r11
    jnz     .Lk_loop

.Lscale_row:
    xorl    %ebx, %ebx

.Lscale_vector_loop:
    cmpq    %r12, %rbx
    jae     .Lscale_scalar_test

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lscale_vector_loop

.Lscale_scalar_test:
    cmpq    %rsi, %rbx
    jae     .Lnext_row

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscale_scalar_test

.Lnext_row:
    addq    %rcx, %r8

    # Advance from A[i+1][i] to A[i+2][i+1].
    leaq    8(%rdx,%rdi), %rdx

    decq    %r9
    jnz     .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
