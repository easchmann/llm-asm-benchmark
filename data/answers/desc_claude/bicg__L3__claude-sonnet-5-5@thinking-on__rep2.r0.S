    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %r10          # r
    # zero s
    xorl    %eax, %eax
1:
    cmpq    %rdi, %rax
    jge     2f
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     1b
2:
    xorl    %r11d, %r11d           # i
3:
    cmpq    %rsi, %r11
    jge     6f
    movsd   (%r10,%r11,8), %xmm1   # r[i]
    xorpd   %xmm0, %xmm0           # sum
    xorl    %eax, %eax             # j
4:
    cmpq    %rdi, %rax
    jge     5f
    movsd   (%rdx,%rax,8), %xmm2   # A[i][j]
    movapd  %xmm2, %xmm3
    mulsd   (%r9,%rax,8), %xmm3
    addsd   %xmm3, %xmm0
    mulsd   %xmm1, %xmm2
    addsd   (%rcx,%rax,8), %xmm2
    movsd   %xmm2, (%rcx,%rax,8)
    incq    %rax
    jmp     4b
5:
    movsd   %xmm0, (%r8,%r11,8)
    leaq    (%rdx,%rdi,8), %rdx
    incq    %r11
    jmp     3b
6:
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
