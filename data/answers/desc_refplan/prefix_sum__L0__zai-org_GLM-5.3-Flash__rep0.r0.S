# void prefix_sum(long n, const long *a, long *out)
# Computes inclusive prefix sums: out[i] = a[0] + a[1] + ... + a[i]
#
# System V AMD64 calling convention:
#   rdi = n (number of elements, >= 1)
#   rsi = a (input array, n elements of 8 bytes)
#   rdx = out (output array, does not overlap a)
#
# Only caller-saved registers are used (rcx, rax, r8), so no
# callee-saved register state needs to be preserved.

        .text
        .globl prefix_sum
        .type  prefix_sum, @function
prefix_sum:
        # rax: running prefix sum, starts at 0
        xor     %eax, %eax
        # rcx: element index i, starts at 0
        xor     %ecx, %ecx
        # r8: base pointer for input array a
        mov     %rsi, %r8

.Lloop:
        # prefix += a[i]  (offset: a + 8*i)
        add     (%r8,%rcx,8), %rax
        # out[i] = prefix  (offset: out + 8*i)
        mov     %rax, (%rdx,%rcx,8)
        # i++
        inc     %rcx
        # while (i < n)
        cmp     %rdi, %rcx
        jl      .Lloop

        ret
        .size prefix_sum, .-prefix_sum
