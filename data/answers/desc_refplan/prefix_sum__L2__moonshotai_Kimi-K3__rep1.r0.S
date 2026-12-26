    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
#   rcx = i, rax = running sum
prefix_sum:
    xorl    %eax, %eax              # running sum = 0
    xorl    %ecx, %ecx              # i = 0
.Lloop:                             # n >= 1, so enter loop directly
    addq    (%rsi,%rcx,8), %rax     # sum += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = sum
    incq    %rcx                    # i++
    cmpq    %rdi, %rcx
    jb      .Lloop                  # while (i < n)
    ret
    .size   prefix_sum, .-prefix_sum
