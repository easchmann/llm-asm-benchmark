    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rax = row stride in bytes (8 * n); rsi = current row of L
    movq    %rdi, %rax
    salq    $3, %rax

    xorl    %r8d, %r8d              # i = 0

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # four partial sums

    leaq    1(%r8), %r10            # r10 = i + 1 = row length
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = row length rounded down to 4
    xorl    %r9d, %r9d              # j = 0

.Lvector_loop:
    cmpq    %r11, %r9
    jge     .Lreduce

    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r9
    jmp     .Lvector_loop

.Lreduce:
    # Sum the four vector lanes into the low scalar lane of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    cmpq    %r10, %r9
    jge     .Lstore

    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r9
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum
    addq    %rax, %rsi              # advance to the next row of L
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
