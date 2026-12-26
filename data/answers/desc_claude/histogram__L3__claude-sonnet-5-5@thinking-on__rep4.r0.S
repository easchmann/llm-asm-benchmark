    .text
    .globl histogram
    .type histogram, @function
histogram:
    # zero hist[0..nbins-1]
    xorl    %eax, %eax
    movq    %rcx, %r8
    movq    %rdx, %r9
1:
    testq   %r9, %r9
    jle     2f
    movq    %rax, (%r8)
    addq    $8, %r8
    decq    %r9
    jmp     1b
2:
    # count
    testq   %rdi, %rdi
    jle     5f
    xorl    %r8d, %r8d          # i = 0
    movq    %rdi, %r9
    andq    $-2, %r9            # n rounded down to even
3:
    cmpq    %r9, %r8
    jge     4f
    movq    (%rsi,%r8,8), %rax
    movq    8(%rsi,%r8,8), %rdx
    incq    (%rcx,%rax,8)
    incq    (%rcx,%rdx,8)
    addq    $2, %r8
    jmp     3b
4:
    cmpq    %rdi, %r8
    jge     5f
    movq    (%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
5:
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
