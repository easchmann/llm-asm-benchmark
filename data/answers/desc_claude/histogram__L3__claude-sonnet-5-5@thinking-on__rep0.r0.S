    .text
    .globl histogram
    .type histogram, @function
histogram:
    movq    %rdi, %r8          # r8 = n
    movq    %rcx, %r9          # r9 = hist
    movq    %rdx, %rcx         # rcx = nbins (count for stosq)
    movq    %r9, %rdi          # rdi = hist (destination)
    xorl    %eax, %eax
    cld
    rep stosq                  # zero hist[0..nbins-1]

    testq   %r8, %r8
    jle     2f
    xorq    %rax, %rax         # i = 0
1:
    movq    (%rsi,%rax,8), %rdx    # v = data[i]
    incq    (%r9,%rdx,8)           # hist[v]++
    incq    %rax
    cmpq    %r8, %rax
    jne     1b
2:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
