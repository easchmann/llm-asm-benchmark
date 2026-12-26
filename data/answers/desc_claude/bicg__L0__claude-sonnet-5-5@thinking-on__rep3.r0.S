    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %rax          # r pointer
    xorpd   %xmm4, %xmm4
    xorq    %r11, %r11
1:  movsd   %xmm4, (%rcx,%r11,8)   # s[j] = 0
    incq    %r11
    cmpq    %rdi, %r11
    jl      1b

    xorq    %r10, %r10             # i = 0
2:  cmpq    %rsi, %r10
    jge     5f
    movsd   (%rax,%r10,8), %xmm1   # r[i]
    xorpd   %xmm0, %xmm0           # q accumulator
    xorq    %r11, %r11             # j = 0
3:  movsd   (%rdx,%r11,8), %xmm2   # A[i*m+j]
    movapd  %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   (%rcx,%r11,8), %xmm3
    movsd   %xmm3, (%rcx,%r11,8)
    mulsd   (%r9,%r11,8), %xmm2
    addsd   %xmm2, %xmm0
    incq    %r11
    cmpq    %rdi, %r11
    jl      3b
    movsd   %xmm0, (%r8,%r10,8)    # q[i]
    leaq    (%rdx,%rdi,8), %rdx    # next row
    incq    %r10
    jmp     2b
5:  ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
