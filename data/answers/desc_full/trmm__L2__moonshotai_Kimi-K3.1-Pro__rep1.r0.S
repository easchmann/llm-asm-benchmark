    .text
    .p2align 4
    .globl trmm
    .type trmm, @function
trmm:
    # Arguments:
    #   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    #
    # For output row i:
    #   B[i,:] = alpha * (B[i,:] +
    #             sum_{k=i+1}^{m-1} A[k,i] * B[k,:])
    #
    # Rows are processed in increasing i order.  Thus every B[k,:]
    # used as a source, k > i, still contains its original value.

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r10
    shlq    $3, %r10                # r10 = B row stride = n * 8
    movq    %rdi, %r11
    shlq    $3, %r11                # r11 = A row stride = m * 8

    vbroadcastsd %xmm0, %ymm15      # all lanes contain alpha

    xorl    %r8d, %r8d              # r8 = i
    movq    %rcx, %r9               # r9 = &B[i,0]

.Lrow_loop:
    leaq    1(%r8), %rax            # k = i + 1
    cmpq    %rdi, %rax
    jae     .Lscale_row             # no strictly-lower entries for this row

    movq    %rdi, %r14
    subq    %rax, %r14              # r14 = number of k iterations

    # r12 = &A[k,i]
    imulq   %r11, %rax              # k * m * 8
    leaq    (%rdx,%r8,8), %r12
    addq    %rax, %r12

    # r13 = &B[k,0], initially k = i + 1
    leaq    (%r9,%r10), %r13

.Lk_loop:
    vbroadcastsd (%r12), %ymm1      # A[k,i]

    movq    %r9, %rbx               # destination: &B[i,j]
    movq    %r13, %rbp              # source:      &B[k,j]
    movq    %rsi, %r15              # columns remaining

.Lupdate_vector_loop:
    cmpq    $4, %r15
    jb      .Lupdate_scalar_test

    vmovupd (%rbx), %ymm0
    vmovupd (%rbp), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)

    addq    $32, %rbx
    addq    $32, %rbp
    subq    $4, %r15
    jmp     .Lupdate_vector_loop

.Lupdate_scalar_test:
    testq   %r15, %r15
    jz      .Lnext_k

.Lupdate_scalar_loop:
    vmovsd  (%rbx), %xmm0
    vmovsd  (%rbp), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)

    addq    $8, %rbx
    addq    $8, %rbp
    decq    %r15
    jnz     .Lupdate_scalar_loop

.Lnext_k:
    addq    %r11, %r12              # next row of A, same column i
    addq    %r10, %r13              # next row of B
    decq    %r14
    jnz     .Lk_loop

.Lscale_row:
    movq    %r9, %rbx
    movq    %rsi, %r15

.Lscale_vector_loop:
    cmpq    $4, %r15
    jb      .Lscale_scalar_test

    vmovupd (%rbx), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)

    addq    $32, %rbx
    subq    $4, %r15
    jmp     .Lscale_vector_loop

.Lscale_scalar_test:
    testq   %r15, %r15
    jz      .Lrow_done

.Lscale_scalar_loop:
    vmovsd  (%rbx), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)

    addq    $8, %rbx
    decq    %r15
    jnz     .Lscale_scalar_loop

.Lrow_done:
    incq    %r8
    addq    %r10, %r9
    cmpq    %rdi, %r8
    jb      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
