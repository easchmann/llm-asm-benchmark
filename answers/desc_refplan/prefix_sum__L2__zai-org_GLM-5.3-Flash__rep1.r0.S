# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
# out[i] = a[0] + a[1] + ... + a[i], for 0 <= i < n
        .text
        .globl prefix_sum
prefix_sum:
        xorl    %eax, %eax          # rax = running sum = 0
        xorl    %ecx, %ecx          # rcx = i = 0
        cmpl    $0, %edi
        je      .Ldone              # n == 0 (spec says n >= 1, but be safe)
.Lloop:
        addq    (%rsi,%rcx,8), %rax # rax += a[i]
        movq    %rax, (%rdx,%rcx,8) # out[i] = rax
        incq    %rcx
        cmpq    %rcx, %rdi
        jne     .Lloop
.Ldone:
        ret
