    .text
    .globl histogram
    .type histogram, @function
histogram:
    # zero hist
    xorl    %eax, %eax
    movq    %rdx, %r8          # r8 = nbins
    movq    %rcx, %r9          # r9 = hist pointer
1:
    testq   %r8, %r8
    jz      2f
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %r8
    jmp     1b
2:
    # count
    xorq    %r8, %r8           # i = 0
3:
    cmpq    %rdi, %r8
    jge     4f
    movq    (%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    incq    %r8
    jmp     3b
4:
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
