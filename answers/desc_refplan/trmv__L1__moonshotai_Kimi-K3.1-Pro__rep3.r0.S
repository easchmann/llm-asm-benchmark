    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rax = row stride in bytes, r8 = row index i
    leaq    (,%rdi,8), %rax
    xorl    %r8d, %r8d

.Lrow_loop:
    # r10 = i + 1, r11 = largest multiple of 4 not exceeding i + 1
    leaq    1(%r8), %r10
    movq    %r10, %r11
    andq    $-4, %r11

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r9d, %r9d

.Lvector_loop:
    cmpq    %r11, %r9
    jge     .Lreduce

    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r9
    jmp     .Lvector_loop

.Lreduce:
    # Reduce the four vector accumulators to a scalar in xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    # r9 already equals r11 after the vector loop.
    cmpq    %r10, %r9
    jge     .Lstore

    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r9
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %rax, %rsi
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
