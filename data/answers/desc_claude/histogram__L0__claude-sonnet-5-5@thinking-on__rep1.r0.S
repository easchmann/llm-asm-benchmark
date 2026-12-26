    .text
    .globl histogram
    .type histogram, @function
histogram:
    movq    %rdi, %r8          # r8 = n
    movq    %rcx, %r9          # r9 = hist
    movq    %rdx, %rcx         # rcx = nbins (count for stosq)
    movq    %r9, %rdi          # rdi = hist (dest)
    xorl    %eax, %eax
    cld
    rep stosq                  # zero hist

    testq   %r8, %r8
    jle     .Ldone
    xorl    %ecx, %ecx         # i = 0
.Lloop:
    movq    (%rsi,%rcx,8), %rax
    incq    (%r9,%rax,8)
    incq    %rcx
    cmpq    %r8, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
