    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %r10          # r
    xorpd   %xmm3, %xmm3
    xorq    %rax, %rax
1:
    movsd   %xmm3, (%rcx,%rax,8)   # s[j] = 0
    incq    %rax
    cmpq    %rdi, %rax
    jl      1b
    xorq    %r11, %r11             # i = 0
2:
    movsd   (%r10,%r11,8), %xmm1   # r[i]
    xorpd   %xmm0, %xmm0           # q accumulator
    xorq    %rax, %rax             # j = 0
3:
    movsd   (%rdx,%rax,8), %xmm2   # A[i*m+j]
    movapd  %xmm2, %xmm4
    mulsd   %xmm1, %xmm4
    addsd   (%rcx,%rax,8), %xmm4
    movsd   %xmm4, (%rcx,%rax,8)   # s[j] += A*r[i]
    mulsd   (%r9,%rax,8), %xmm2
    addsd   %xmm2, %xmm0           # q_acc += A*p[j]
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
