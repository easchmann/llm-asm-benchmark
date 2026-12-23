    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    xorl    %r11d, %r11d
    xorpd   %xmm0, %xmm0
.Lzero:
    movsd   %xmm0, (%r8,%r11,8)
    incq    %r11
    cmpq    %rsi, %r11
    jne     .Lzero

    movq    %rsi, %r10
    andq    $-4, %r10
.Lrow:
    testq   %rdi, %rdi
    jz      .Ldone
    xorpd   %xmm0, %xmm0
    xorl    %r11d, %r11d
.Ldot:
    movsd   (%rdx,%r11,8), %xmm1
    mulsd   (%rcx,%r11,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r11
    cmpq    %rsi, %r11
    jne     .Ldot
    movsd   %xmm0, (%r9)
    addq    $8, %r9
    vbroadcastsd %xmm0, %ymm2
    xorl    %r11d, %r11d
.Lvec:
    cmpq    %r10, %r11
    jae     .Lvecend
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm3
    vaddpd  (%r8,%r11,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r11,8)
    addq    $4, %r11
    jmp     .Lvec
.Lvecend:
    vzeroupper
.Ltail:
    cmpq    %rsi, %r11
    jae     .Lnext
    movsd   (%rdx,%r11,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r8,%r11,8), %xmm1
    movsd   %xmm1, (%r8,%r11,8)
    incq    %r11
    jmp     .Ltail
.Lnext:
    leaq    (%rdx,%rsi,8), %rdx
    decq    %rdi
    jmp     .Lrow
.Ldone:
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
