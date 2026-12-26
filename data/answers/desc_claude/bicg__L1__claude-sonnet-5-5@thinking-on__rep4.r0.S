    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %rax            # r pointer
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %r10d, %r10d
1:
    cmpq    %rdi, %r10
    jge     2f
    vmovsd  %xmm0, (%rcx,%r10,8)
    incq    %r10
    jmp     1b
2:
    movq    %rdi, %r10
    andq    $-4, %r10                # m rounded down to multiple of 4
3:                                   # row loop (rsi = rows remaining)
    testq   %rsi, %rsi
    jle     9f
    vbroadcastsd (%rax), %ymm1
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r11d, %r11d
4:
    cmpq    %r10, %r11
    jge     5f
    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd  (%r9,%r11,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  (%rcx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r11,8)
    addq    $4, %r11
    jmp     4b
5:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
6:
    cmpq    %rdi, %r11
    jge     7f
    vmovsd  (%rdx,%r11,8), %xmm2
    vmulsd  (%r9,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  (%rcx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%r11,8)
    incq    %r11
    jmp     6b
7:
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8
    addq    $8, %rax
    leaq    (%rdx,%rdi,8), %rdx
    decq    %rsi
    jmp     3b
9:
    vzeroupper
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
