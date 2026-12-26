    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %eax, %eax              # rax = running sum s = 0
    xorl    %ecx, %ecx              # rcx = index i = 0
.Lloop:                             # n >= 1, so do-while is safe
    addq    (%rsi,%rcx,8), %rax     # s += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = s
    incq    %rcx                    # i++
    cmpq    %rdi, %rcx
    jb      .Lloop                  # repeat while i < n
    ret
    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
