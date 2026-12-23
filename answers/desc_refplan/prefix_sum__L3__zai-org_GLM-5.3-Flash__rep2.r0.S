# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: n = rdi, a = rsi, out = rdx
# Computes inclusive prefix sums: out[i] = a[0] + ... + a[i]

.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xor     %eax, %eax          # rax = 0, running sum
    xor     %ecx, %ecx          # rcx = 0, element index i
.Lloop:
    add     (%rsi,%rcx,8), %rax # rax += a[i]
    mov     %rax, (%rdx,%rcx,8) # out[i] = rax
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lloop
    ret
.size prefix_sum, .-prefix_sum
.section .note.GNU-stack,"",@progbits
