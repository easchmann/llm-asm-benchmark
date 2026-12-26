    .text
    .globl histogram
    .type histogram, @function
histogram:
    movq    %rdi, %r8          # r8 = n
    movq    %rcx, %rdi         # rdi = hist (dest for stos)
    movq    %rdx, %rcx         # rcx = nbins (count)
    xorl    %eax, %eax
    cld
    rep stosq                  # zero hist
    # rdi now clobbered; hist pointer is lost, recover it
    # after stosq, rdi = hist + nbins*8
    # recompute: we need the original hist pointer
    movq    %rdi, %r9
    # nbins was in rdx (preserved)
    leaq    (,%rdx,8), %r10
    subq    %r10, %r9          # r9 = hist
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
