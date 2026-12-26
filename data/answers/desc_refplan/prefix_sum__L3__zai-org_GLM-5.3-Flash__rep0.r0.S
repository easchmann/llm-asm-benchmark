# void prefix_sum(long n, const long *a, long *out)
# Computes out[i] = a[0] + a[1] + ... + a[i] for i in [0, n).
#
# System V AMD64 calling convention:
#   rdi = n  (element count, >= 1)
#   rsi = a  (pointer to source array, 64-bit signed elements)
#   rdx = out (pointer to destination array, does not overlap a)
#
# Register usage:
#   rax = running prefix sum
#   rcx = element index i
#
# out[i] depends on all a[j], j <= i, including a[i] itself (inclusive),
# so the dependency chain is inherently sequential; a simple scalar loop
# is used. Overflow wraps, matching two's complement 64-bit add.

        .text
        .globl prefix_sum
prefix_sum:
        xor     %eax, %eax          # running sum = 0
        xor     %ecx, %ecx          # i = 0
.Lloop:
        add     (%rsi,%rcx,8), %rax # sum += a[i]
        mov     %rax, (%rdx,%rcx,8) # out[i] = sum
        inc     %rcx                # ++i
        cmp     %rdi, %rcx          # i < n ?
        jl      .Lloop
        ret
        .size   prefix_sum, . - prefix_sum
