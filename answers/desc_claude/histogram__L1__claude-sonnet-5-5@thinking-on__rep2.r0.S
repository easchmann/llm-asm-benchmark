    .text
    .globl histogram
    .type histogram, @function
histogram:
    movq    %rdi, %r8          # r8 = n
    movq    %rcx, %rdi         # rdi = hist (destination)
    movq    %rdx, %rcx         # rcx = nbins (count)
    xorl    %eax, %eax
    movq    %rdi, %r9          # r9 = hist base
    cld
    rep stosq
    xorl    %ecx, %ecx         # i = 0
    testq   %r8, %r8
    jle     2f
1:
    movq    (%rsi,%rcx,8), %rax
    incq    (%r9,%rax,8)
    incq    %rcx
    cmpq    %r8, %rcx
    jl      1b
2:
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
