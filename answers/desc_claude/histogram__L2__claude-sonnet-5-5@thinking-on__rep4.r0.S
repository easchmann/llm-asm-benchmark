    .text
    .globl histogram
    .type histogram, @function
histogram:
    movq    %rdi, %r8          # r8 = n
    movq    %rcx, %r9          # r9 = hist
    movq    %rdx, %rcx         # rcx = nbins (count)
    movq    %r9, %rdi          # rdi = hist (dest)
    xorl    %eax, %eax
    cld
    rep stosq                  # zero hist
    xorq    %rax, %rax         # i = 0
1:
    cmpq    %r8, %rax
    jge     2f
    movq    (%rsi,%rax,8), %rdx
    incq    (%r9,%rdx,8)
    incq    %rax
    jmp     1b
2:
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
