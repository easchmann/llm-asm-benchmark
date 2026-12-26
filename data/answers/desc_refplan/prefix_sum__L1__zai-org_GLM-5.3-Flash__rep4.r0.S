# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: n = rdi, a = rsi, out = rdx
    .text
    .globl prefix_sum
prefix_sum:
    xor     %eax, %eax          # s = 0
    xor     %ecx, %ecx          # i = 0
    test    %rdi, %rdi
    jle     .Ldone              # n >= 1 guaranteed, but guard anyway
.Lloop:
    add     (%rsi,%rcx,8), %rax # s += a[i]
    mov     %rax, (%rdx,%rcx,8) # out[i] = s
    inc     %rcx                # i++
    cmp     %rdi, %rcx          # while (i < n)
    jl      .Lloop
.Ldone:
    ret
