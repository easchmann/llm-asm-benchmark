    .text
    .globl histogram
    .type histogram, @function
histogram:
    # zero hist
    xorl    %eax, %eax
    movq    %rcx, %r8
    movq    %rdx, %r9
1:
    movq    %rax, (%r8)
    addq    $8, %r8
    decq    %r9
    jnz     1b

    # count
    xorl    %eax, %eax          # i = 0
2:
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      2b
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
