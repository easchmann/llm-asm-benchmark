# void prefix_sum(long n, const long *a, long *out)
# Computes the running (prefix) sum of a[] into out[].
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = a
#   rdx = out
#
    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    # rcx = running sum s = 0
    xor     %ecx, %ecx
    # rax = index i = 0
    xor     %eax, %eax
    # Guard: n >= 1 per contract, but tolerate n == 0 gracefully.
    test    %rdi, %rdi
    jz      .Ldone

.Lloop:
    add     (%rsi,%rax,8), %rcx     # s += a[i]
    mov     %rcx, (%rdx,%rax,8)     # out[i] = s
    inc     %rax                    # i++
    cmp     %rax, %rdi
    jne     .Lloop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
