    .text
    .p2align 4
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = current row of L, rdx = x, rcx = y
    xorl    %r8d, %r8d              # i = 0

.Lrow_loop:
    leaq    1(%r8), %r10            # number of used entries: i + 1
    movq    %r10, %r11
    andq    $-4, %r11               # vectorized column count

    vxorpd  %ymm0, %ymm0, %ymm0     # four partial sums
    xorl    %r9d, %r9d              # j = 0
    cmpq    %r11, %r9
    jae     .Lreduce

.Lvector_loop:
    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jb      .Lvector_loop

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
    incq    %r8
    leaq    (%rsi,%rdi,8), %rsi     # advance L by one row
    cmpq    %rdi, %r8
    jb      .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
