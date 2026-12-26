    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %r10          # r
    # zero s
    xorl    %eax, %eax
1:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      1b

    movq    %rdi, %r11
    andq    $-4, %r11              # vector limit

2:  # row loop (rsi = rows remaining)
    vbroadcastsd (%r10), %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %eax, %eax
    cmpq    %r11, %rax
    jge     4f
3:
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      3b
4:
    cmpq    %rdi, %rax
    jge     6f
5:
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    cmpq    %rdi, %rax
    jl      5b
6:
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)
    addq    $8, %r8
    addq    $8, %r10
    leaq    (%rdx,%rdi,8), %rdx
    decq    %rsi
    jnz     2b

    vzeroupper
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
