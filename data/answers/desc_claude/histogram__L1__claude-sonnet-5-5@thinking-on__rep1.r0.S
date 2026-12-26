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
    rep stosq                  # zero hist

    xorl    %eax, %eax         # i = 0
    testq   %r8, %r8
    jle     .Ldone
.Lloop:
    movq    (%rsi,%rax,8), %rdx
    incq    (%r9,%rdx,8)
    incq    %rax
    cmpq    %r8, %rax
    jl      .Lloop
.Ldone:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
