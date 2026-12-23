    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = m, r13 = n, r14 = A, r15 = B
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # Keep alpha replicated in all four lanes.
    vbroadcastsd %xmm0, %ymm15

    # rbp = A row stride in bytes; rsi = B row stride in bytes.
    movq    %r12, %rbp
    shlq    $3, %rbp
    shlq    $3, %rsi

    # For each row i:
    #   B[i,:] = B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:]
    #   B[i,:] = alpha * B[i,:]
    # Processing rows upward ensures every B[k,:] read is still original.
    xorl    %ebx, %ebx              # i = 0
    movq    %r15, %rdi              # rdi = &B[i,0]

.Lrow_loop:
    # rdx = &A[i+1,i], rcx = &B[i+1,0].
    leaq    1(%rbx), %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r14,%rax,8), %rdx
    leaq    (%rdi,%rsi), %rcx

    # r8 = number of contributing rows below row i.
    movq    %r12, %r8
    subq    %rbx, %r8
    decq    %r8
    jz      .Lscale_row

.Lk_loop:
    vbroadcastsd (%rdx), %ymm1      # A[k,i]

    xorl    %r9d, %r9d              # j = 0
    movq    %r13, %r10
    andq    $-4, %r10               # vectorized column bound

.Lk_vector_loop:
    cmpq    %r10, %r9
    jae     .Lk_scalar_loop

    vmovupd (%rdi,%r9,8), %ymm0
    vmovupd (%rcx,%r9,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r9,8)

    addq    $4, %r9
    jmp     .Lk_vector_loop

.Lk_scalar_loop:
    cmpq    %r13, %r9
    jae     .Lnext_k

    vmovsd  (%rdi,%r9,8), %xmm0
    vmulsd  (%rcx,%r9,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r9,8)

    incq    %r9
    jmp     .Lk_scalar_loop

.Lnext_k:
    addq    %rbp, %rdx              # next row of A, same column
    addq    %rsi, %rcx              # next row of B
    decq    %r8
    jnz     .Lk_loop

.Lscale_row:
    xorl    %r9d, %r9d
    movq    %r13, %r10
    andq    $-4, %r10

.Lscale_vector_loop:
    cmpq    %r10, %r9
    jae     .Lscale_scalar_loop

    vmovupd (%rdi,%r9,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r9,8)

    addq    $4, %r9
    jmp     .Lscale_vector_loop

.Lscale_scalar_loop:
    cmpq    %r13, %r9
    jae     .Lnext_row

    vmovsd  (%rdi,%r9,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r9,8)

    incq    %r9
    jmp     .Lscale_scalar_loop

.Lnext_row:
    incq    %rbx
    addq    %rsi, %rdi
    cmpq    %r12, %rbx
    jb      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
