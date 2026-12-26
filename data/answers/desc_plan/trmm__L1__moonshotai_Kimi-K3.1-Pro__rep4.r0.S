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

    # Broadcast alpha before XMM0 is reused as an accumulator.
    vbroadcastsd %xmm0, %ymm15

    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n
    movq    %rdx, %r14              # r14 = A
    movq    %rcx, %r15              # r15 = B

    leaq    0(,%rdi,8), %r8         # r8  = A row stride = 8*m
    leaq    0(,%rsi,8), %r9         # r9  = B row stride = 8*n
    andq    $-4, %rsi               # rsi = n rounded down to a multiple of 4

    movq    %r15, %rdi              # rdi = address of current B row
    leaq    (%r14,%r8), %rdx        # rdx = &A[1][0] for row i = 0
    xorl    %ebx, %ebx              # rbx = i = 0

.Lrow_loop:
    xorl    %ebp, %ebp              # rbp = j = 0

.Lvector_test:
    cmpq    %rsi, %rbp
    jge     .Lscalar_test

    # Process B[i][j..j+3].
    leaq    (%rdi,%rbp,8), %r10     # r10 = &B[i][j]
    vmovupd (%r10), %ymm0           # accumulator = original B values

    movq    %r12, %rcx
    subq    %rbx, %rcx
    decq    %rcx                    # rcx = K = m-i-1
    testq   %rcx, %rcx
    jz      .Lvector_scale

    movq    %rdx, %r11              # r11 = &A[i+1][i]
    leaq    (%r10,%r9), %rax        # rax = &B[i+1][j]

.Lvector_k_loop:
    vbroadcastsd (%r11), %ymm1      # A[k][i]
    vmovupd (%rax), %ymm2           # B[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    %r8, %r11               # advance A to row k+1
    addq    %r9, %rax               # advance B to row k+1
    decq    %rcx
    jnz     .Lvector_k_loop

.Lvector_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)

    addq    $4, %rbp
    jmp     .Lvector_test

.Lscalar_test:
    cmpq    %r13, %rbp
    jge     .Lrow_done

    # Process one remaining scalar column.
    leaq    (%rdi,%rbp,8), %r10     # r10 = &B[i][j]
    vmovsd  (%r10), %xmm0

    movq    %r12, %rcx
    subq    %rbx, %rcx
    decq    %rcx                    # rcx = K = m-i-1
    testq   %rcx, %rcx
    jz      .Lscalar_scale

    movq    %rdx, %r11              # r11 = &A[i+1][i]
    leaq    (%r10,%r9), %rax        # rax = &B[i+1][j]

.Lscalar_k_loop:
    vmovsd  (%r11), %xmm1           # A[k][i]
    vmovsd  (%rax), %xmm2           # B[k][j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    %r8, %r11
    addq    %r9, %rax
    decq    %rcx
    jnz     .Lscalar_k_loop

.Lscalar_scale:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)

    incq    %rbp
    jmp     .Lscalar_test

.Lrow_done:
    addq    %r9, %rdi               # next B row
    leaq    8(%rdx,%r8), %rdx       # &A[i+1][i] -> &A[i+2][i+1]
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lrow_loop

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
