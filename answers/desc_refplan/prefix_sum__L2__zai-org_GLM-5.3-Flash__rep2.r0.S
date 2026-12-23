# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: n in rdi, a in rsi, out in rdx
# Computes out[i] = a[0] + a[1] + ... + a[i] (inclusive prefix sum), 0 <= i < n.

    .text
    .globl prefix_sum

prefix_sum:
    xorl    %eax, %eax          # rax = running sum = 0
    xorl    %ecx, %ecx          # rcx = index i = 0
    movq    %rdi, %r8           # r8 = n

.Lloop:
    cmpq    %r8, %rcx           # i < n ?
    jge     .Ldone
    addq    (%rsi,%rcx,8), %rax # rax += a[i]
    movq    %rax, (%rdx,%rcx,8) # out[i] = rax
    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret
