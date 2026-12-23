    .text
    .globl histogram
    .type histogram, @function
# rdi=n, rsi=data, rdx=nbins, rcx=hist
histogram:
    # zero hist
    movq    %rcx, %r8
    movq    %rdx, %r9
    xorl    %eax, %eax
1:
    testq   %r9, %r9
    jz      2f
    movq    %rax, (%r8)
    addq    $8, %r8
    decq    %r9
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
