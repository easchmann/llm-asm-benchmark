    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %r10          # r
    xorl    %eax, %eax
    xorpd   %xmm0, %xmm0
1:
    movsd   %xmm0, (%rcx,%rax,8)   # s[j] = 0
    incq    %rax
    cmpq    %rdi, %rax
    jl      1b

    xorl    %r11d, %r11d           # i = 0
2:
    movsd   (%r10,%r11,8), %xmm1   # r[i]
    xorpd   %xmm0, %xmm0           # sum = 0
    xorl    %eax, %eax             # j = 0
3:
    movsd   (%rdx,%rax,8), %xmm2   # A[i][j]
    movapd  %xmm2, %xmm3
    mulsd   (%r9,%rax,8), %xmm3    # A*p[j]
    addsd   %xmm3, %xmm0
    mulsd   %xmm1, %xmm2           # A*r[i]
    addsd   (%rcx,%rax,8), %xmm2
    movsd   %xmm2, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      3b
    movsd   %xmm0, (%r8,%r11,8)    # q[i]
    leaq    (%rdx,%rdi,8), %rdx    # next row
    incq    %r11
    cmpq    %rsi, %r11
    jl      2b
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
