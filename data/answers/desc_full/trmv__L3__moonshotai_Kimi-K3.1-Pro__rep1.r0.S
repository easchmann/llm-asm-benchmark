    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # r10 = row stride in bytes, r8 = current row index
    movq    %rdi, %r10
    shlq    $3, %r10
    xorl    %r8d, %r8d

.Lrow_loop:
    # Row i contains i+1 participating elements.
    leaq    1(%r8), %r11          # r11 = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulators

    # Process groups of four columns.
    movq    %r11, %rax
    andq    $-4, %rax             # vectorized column count
    xorl    %r9d, %r9d            # r9 = column index
    testq   %rax, %rax
    je      .Ltail_test

.Lvector_loop:
    vmovupd (%rsi,%r9,8), %ymm1
    vmovupd (%rdx,%r9,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %rax, %r9
    jb      .Lvector_loop

    # Reduce the four double-precision accumulators to one scalar.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail_test:
    cmpq    %r11, %r9
    jae     .Lstore

.Ltail_loop:
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    cmpq    %r11, %r9
    jb      .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
    addq    %r10, %rsi            # advance to the next matrix row
    cmpq    %rdi, %r8
    jb      .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
