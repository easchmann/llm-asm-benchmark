    .text
    .globl atax
    .type atax, @function
atax:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r11, %r11
1:  vmovsd  %xmm0, (%r8,%r11,8)
    incq    %r11
    cmpq    %rsi, %r11
    jl      1b

    xorq    %r10, %r10              # i
2:  # dot product (sequential order)
    vxorpd  %xmm1, %xmm1, %xmm1
    xorq    %r11, %r11
3:  vmovsd  (%rdx,%r11,8), %xmm2
    vmulsd  (%rcx,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %r11
    cmpq    %rsi, %r11
    jl      3b

    vmovsd  %xmm1, (%r9,%r10,8)
    vbroadcastsd %xmm1, %ymm3

    xorq    %r11, %r11
    movq    %rsi, %rax
    subq    $4, %rax                # last vector start index
4:  cmpq    %rax, %r11
    jg      5f
    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  (%r8,%r11,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r11,8)
    addq    $4, %r11
    jmp     4b
5:  cmpq    %rsi, %r11
    jge     6f
    vmovsd  (%rdx,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r8,%r11,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r11,8)
    incq    %r11
    jmp     5b
6:  leaq    (,%rsi,8), %rax
    addq    %rax, %rdx
    incq    %r10
    cmpq    %rdi, %r10
    jl      2b

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
