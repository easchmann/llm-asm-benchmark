    .text
    .globl histogram
    .type histogram, @function
histogram:
    # zero hist[0..nbins)
    xorl    %eax, %eax
    xorq    %r8, %r8
1:
    cmpq    %rdx, %r8
    jge     2f
    movq    %rax, (%rcx,%r8,8)
    incq    %r8
    jmp     1b
2:
    # count
    xorq    %r8, %r8
3:
    cmpq    %rdi, %r8
    jge     4f
    movq    (%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    incq    %r8
    jmp     3b
4:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
