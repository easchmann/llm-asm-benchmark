    .text
    .globl trmv
    .type  trmv, @function
trmv:
    # r8  = row stride in bytes (8 * n)
    # rsi = pointer to the current row of L
    # r9  = row index i
    # r10 = current row length m = i + 1
    leaq    (,%rdi,8), %r8
    xorl    %r9d, %r9d
    movl    $1, %r10d

.Ltrmv_row:
    xorl    %r11d, %r11d          # j = 0
    movq    %r10, %rax
    andq    $-4, %rax              # vector limit = m rounded down to 4
    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator = 0

    cmpq    %rax, %r11
    jae     .Ltrmv_reduce

.Ltrmv_vector:
    vmovupd (%rsi,%r11,8), %ymm1
    vmulpd  (%rdx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Ltrmv_vector

.Ltrmv_reduce:
    # Add the high and low 128-bit halves, then the two doubles.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    # Accumulate the remaining zero to three elements.
    cmpq    %r10, %r11
    jae     .Ltrmv_store

.Ltrmv_scalar:
    vmovsd  (%rdx,%r11,8), %xmm2
    vmulsd  (%rsi,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %r11
    cmpq    %r10, %r11
    jb      .Ltrmv_scalar

.Ltrmv_store:
    vmovsd  %xmm1, (%rcx,%r9,8)
    addq    %r8, %rsi              # advance to the next row of L
    incq    %r9
    incq    %r10
    cmpq    %rdi, %r9
    jb      .Ltrmv_row

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
