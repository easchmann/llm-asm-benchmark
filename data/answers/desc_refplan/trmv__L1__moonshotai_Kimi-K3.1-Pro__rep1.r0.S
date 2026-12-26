    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = current row of L, rdx = x, rcx = y
    leaq    0(,%rdi,8), %rax       # row stride in bytes
    xorl    %r8d, %r8d             # i = 0

.Lrow:
    leaq    1(%r8), %r10           # r10 = i + 1
    movq    %r10, %r11
    andq    $-4, %r11              # r11 = (i + 1) rounded down to a multiple of 4
    xorl    %r9d, %r9d             # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0    # four-lane accumulator

    testq   %r11, %r11
    je      .Lreduce

.Lvector:
    vmovupd (%rdx,%r9,8), %ymm1
    vmulpd  (%rsi,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jb      .Lvector

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_test:
    cmpq    %r10, %r9
    jae     .Lstore
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar_test

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %rax, %rsi             # advance to the next row of L
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
