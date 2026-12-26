    .text
    .globl trmm
    .type trmm, @function
trmm:
    # Arguments:
    #   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11
    shlq    $3, %r11                # A row stride: m * 8
    movq    %rsi, %rax
    shlq    $3, %rax                # B row stride: n * 8

    movq    %rsi, %r15
    andq    $-4, %r15               # Largest multiple of 4 not exceeding n

    movq    %rdi, %r9               # Number of rows left to process
    decq    %rdi                    # Number of k terms for row 0: m - 1
    leaq    (%rdx, %r11), %r8       # &A[1*m + 0]
    movq    %rcx, %r10              # Pointer to current row of B

    vbroadcastsd %xmm0, %ymm4       # Vector copies of alpha

.Lrow_loop:
    xorl    %ebx, %ebx              # j = 0

.Lvector_test:
    cmpq    %r15, %rbx
    jge     .Lscalar_test

    # Process four consecutive columns.  The accumulation over k remains
    # in the same order as in the source loop.
    vmovupd (%r10, %rbx, 8), %ymm1
    testq   %rdi, %rdi
    jz      .Lvector_scale

    movq    %rdi, %r12              # Number of k terms
    movq    %r8, %r13               # Current A element
    leaq    (%r10, %rax), %r14      # B row i + 1

.Lvector_k_loop:
    vbroadcastsd (%r13), %ymm2
    vmovupd (%r14, %rbx, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    %r11, %r13              # Next row of A, same column
    addq    %rax, %r14              # Next row of B
    decq    %r12
    jnz     .Lvector_k_loop

.Lvector_scale:
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%r10, %rbx, 8)
    addq    $4, %rbx
    jmp     .Lvector_test

.Lscalar_test:
    cmpq    %rsi, %rbx
    jge     .Lrow_done

    vmovsd  (%r10, %rbx, 8), %xmm1
    testq   %rdi, %rdi
    jz      .Lscalar_scale

    movq    %rdi, %r12
    movq    %r8, %r13
    leaq    (%r10, %rax), %r14

.Lscalar_k_loop:
    vmovsd  (%r13), %xmm2
    vmulsd  (%r14, %rbx, 8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    addq    %r11, %r13
    addq    %rax, %r14
    decq    %r12
    jnz     .Lscalar_k_loop

.Lscalar_scale:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10, %rbx, 8)
    incq    %rbx
    jmp     .Lscalar_test

.Lrow_done:
    addq    %rax, %r10              # Advance to the next row of B

    # For successive i, &A[(i+1)*m+i] advances by (m+1) elements.
    leaq    8(%r8, %r11, 1), %r8

    decq    %rdi                    # One fewer k term in the next row
    decq    %r9
    jnz     .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
