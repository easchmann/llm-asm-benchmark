# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: n = rdi, a = rsi, out = rdx
# Computes inclusive prefix sum: out[i] = a[0] + a[1] + ... + a[i]

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax          # rax = running sum s = 0
    xorl    %ecx, %ecx          # rcx = index i = 0
    testq   %rdi, %rdi
    jle     .Ldone              # n <= 0: nothing to do (n >= 1 per spec, but safe)

.Lloop:
    addq    (%rsi,%rcx,8), %rax # s += a[i]
    movq    %rax, (%rdx,%rcx,8) # out[i] = s
    incq    %rcx                # i++
    cmpq    %rdi, %rcx
    jl      .Lloop              # while i < n

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
