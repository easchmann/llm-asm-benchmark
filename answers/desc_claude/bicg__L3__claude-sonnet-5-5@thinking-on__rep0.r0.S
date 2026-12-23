    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %r10          # r
    # zero s
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
1:
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      1b

    xorq    %r11, %r11             # i
2:
    movsd   (%r10,%r11,8), %xmm1   # r[i]
    xorpd   %xmm0, %xmm0           # q accumulator
    xorq    %rax, %rax             # j
3:
    movsd   (%rdx,%rax,8), %xmm2   # A[i][j]
    movapd  %xmm2, %xmm3
    mulsd   (%r9,%rax,8), %xmm3
    addsd   %xmm3, %xmm0
    mulsd   %xmm1, %xmm2
    addsd   (%rcx,%rax,8), %xmm2
    movsd   %xmm2, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      3b

    movsd   %xmm0, (%r8,%r11,8)
    leaq    (%rdx,%rdi,8), %rdx
    incq    %r11
    cmpq    %rsi, %r11
    jl      2b
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
