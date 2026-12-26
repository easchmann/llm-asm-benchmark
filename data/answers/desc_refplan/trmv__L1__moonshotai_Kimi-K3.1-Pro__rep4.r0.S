    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    # rax = row stride in bytes (8 * n)
    movq    %rdi, %rax
    salq    $3, %rax

    # r8 = i
    xorl    %r8d, %r8d

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0

    # r10 = i + 1, the number of entries used in this row
    leaq    1(%r8), %r10

    # r11 = number of entries handled by the four-lane loop
    movq    %r10, %r11
    andq    $-4, %r11

    # r9 = j
    xorl    %r9d, %r9d

.Lvector_loop:
    cmpq    %r11, %r9
    jae     .Lreduce

    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r9
    jmp     .Lvector_loop

.Lreduce:
    # Sum the four accumulator lanes into the low element of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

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

    # Advance to the next row of L.
    addq    %rax, %rsi
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow_loop

    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
