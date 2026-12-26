    .text
    .globl histogram
    .type histogram, @function
histogram:
    movq    %rdi, %r8          # r8 = n
    movq    %rcx, %r9          # r9 = hist
    movq    %rcx, %rdi         # dest = hist
    movq    %rdx, %rcx         # count = nbins
    xorl    %eax, %eax
    cld
    rep stosq
    # count loop
    testq   %r8, %r8
    jle     2f
    xorl    %eax, %eax         # index
1:
    movq    (%rsi,%rax,8), %rdx
    incq    (%r9,%rdx,8)
    incq    %rax
    cmpq    %r8, %rax
    jne     1b
2:
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
