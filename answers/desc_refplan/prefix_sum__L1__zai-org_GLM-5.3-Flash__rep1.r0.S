# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: n in rdi, a in rsi, out in rdx
# Computes inclusive prefix sums: out[i] = a[0] + a[1] + ... + a[i]

    .globl prefix_sum
    .text
prefix_sum:
    xor     %eax, %eax          # rax = 0 (running sum)
    xor     %ecx, %ecx          # rcx = 0 (index i)
    test    %rdi, %rdi
    jle     .Ldone              # n <= 0: nothing to do (n >= 1 anyway)

.Lloop:
    add     (%rsi,%rcx,8), %rax # rax += a[i]
    mov     %rax, (%rdx,%rcx,8) # out[i] = rax
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
