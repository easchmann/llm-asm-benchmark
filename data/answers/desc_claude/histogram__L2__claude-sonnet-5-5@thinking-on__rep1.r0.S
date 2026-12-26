    .text
    .globl histogram
    .type histogram, @function
histogram:
    # zero hist (nbins longs)
    xorl    %eax, %eax
    movq    %rdx, %r8
    movq    %rcx, %r9
1:
    testq   %r8, %r8
    jle     2f
    movq    %rax, (%r9)
    addq    $8, %r9
    decq    %r8
    jmp     1b
2:
    # count
    xorl    %r8d, %r8d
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
