    .text
    .globl histogram
    .type histogram, @function
histogram:
    # zero hist
    xorl    %eax, %eax
    xorq    %r8, %r8
1:
    movq    %rax, (%rcx,%r8,8)
    incq    %r8
    cmpq    %rdx, %r8
    jb      1b

    # count
    xorq    %r8, %r8
2:
    movq    (%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    incq    %r8
    cmpq    %rdi, %r8
    jb      2b
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
