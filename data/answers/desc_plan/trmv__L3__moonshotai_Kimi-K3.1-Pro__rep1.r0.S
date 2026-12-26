    .text
    .globl trmv
    .type trmv, @function
trmv:
    # r11 = matrix row stride in bytes (8 * n)
    movq    %rdi, %r11
    salq    $3, %r11

    # r8 = row index i; rsi already points to row 0
    xorl    %r8d, %r8d

.Lrow_loop:
    # r9 = m = i + 1, rax = q = m rounded down to a multiple of 4
    leaq    1(%r8), %r9
    movq    %r9, %rax
    andq    $-4, %rax

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d          # j = 0

    cmpq    %rax, %r10
    jge     .Lreduce

.Lvector_loop:
    vmovupd (%rsi,%r10,8), %ymm1
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r10
    cmpq    %rax, %r10
    jl      .Lvector_loop

.Lreduce:
    # Sum the four vector accumulator lanes into xmm0's low double.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # r10 is q here; handle the remaining zero to three elements.
    cmpq    %r9, %r10
    jge     .Lstore

.Ltail_loop:
    vmovsd  (%rsi,%r10,8), %xmm1
    vmulsd  (%rdx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r10
    cmpq    %r9, %r10
    jl      .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    addq    %r11, %rsi            # next matrix row
    incq    %r8
    cmpq    %rdi, %r8
    jne     .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
