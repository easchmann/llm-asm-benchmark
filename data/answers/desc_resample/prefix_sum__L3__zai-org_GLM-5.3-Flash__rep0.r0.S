# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: rdi = n, rsi = a, rdx = out
# Computes out[i] = a[0] + a[1] + ... + a[i]

    .text
    .globl prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # rax = running sum, starts at 0
    xorl    %ecx, %ecx              # rcx = index i, starts at 0

.Lloop:
    addq    (%rsi,%rcx,8), %rax     # sum += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = sum
    incq    %rcx                    # i++
    cmpq    %rdi, %rcx              # while (i < n)
    jb      .Lloop

    ret
    .size   prefix_sum, .-prefix_sum
