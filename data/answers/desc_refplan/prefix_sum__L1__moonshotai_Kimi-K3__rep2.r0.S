    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    # rdi = n (>= 1), rsi = a, rdx = out
    xorl    %eax, %eax              # rax = running sum s = 0
    xorl    %ecx, %ecx              # rcx = index i = 0
.Lloop:
    addq    (%rsi,%rcx,8), %rax     # s += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = s
    incq    %rcx                    # ++i
    cmpq    %rdi, %rcx              # i < n ?
    jb      .Lloop
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
