    .text
    .globl  trmv
    .type   trmv, @function
    .p2align 4
trmv:
    # rdi = n, rsi = current row of L, rdx = x, rcx = y
    xorl    %r8d, %r8d              # i = 0
    movq    %rdi, %rax
    shlq    $3, %rax                # row stride in bytes: 8*n

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # four-lane partial sums
    leaq    1(%r8), %r10            # r10 = i + 1 = row length
    movq    %r10, %r11
    andq    $-4, %r11               # number of entries in vector part
    xorl    %r9d, %r9d              # j = 0

    testq   %r11, %r11
    je      .Lreduce

.Lvector_loop:
    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jb      .Lvector_loop

.Lreduce:
    # Reduce the four partial sums to the scalar in xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # r9 is already r11; process columns r11 through i.
.Lscalar_loop:
    cmpq    %r10, %r9
    jae     .Lstore
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
    addq    %rax, %rsi              # advance to the next row of L
    cmpq    %rdi, %r8
    jb      .Lrow_loop

    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
