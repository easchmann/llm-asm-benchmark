# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: n in rdi, a in rsi, out in rdx
# Computes inclusive prefix sums: out[i] = a[0] + ... + a[i]

.text
.globl prefix_sum
prefix_sum:
    xor     %eax, %eax          # rax = running sum = 0
    xor     %ecx, %ecx          # rcx = index i = 0

.Lloop:
    cmp     %rdi, %rcx          # i < n ?
    jge     .Ldone
    mov     (%rsi,%rcx,8), %r8  # r8 = a[i]
    add     %r8, %rax           # rax += a[i]  (64-bit two's complement wrap OK)
    mov     %rax, (%rdx,%rcx,8) # out[i] = rax (inclusive prefix sum)
    inc     %rcx
    jmp     .Lloop

.Ldone:
    ret
