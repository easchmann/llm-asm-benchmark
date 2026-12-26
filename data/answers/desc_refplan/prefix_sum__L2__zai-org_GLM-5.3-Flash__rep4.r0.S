# void prefix_sum(long n, const long *a, long *out)
#
# Computes the inclusive prefix sum: out[i] = a[0] + a[1] + ... + a[i].
# Each output depends on the previous ones, so a scalar loop is used
# (no vectorization is possible due to the running-sum dependency).
#
# System V AMD64 calling convention:
#   rdi = n (number of elements, >= 1)
#   rsi = a (pointer to source array)
#   rdx = out (pointer to output array, does not overlap a)
#
# Only caller-saved registers are used; no callee-saved state touched.

        .text
        .globl prefix_sum
        .type  prefix_sum, @function
prefix_sum:
        xorl    %eax, %eax              # rax = running sum = 0
        xorl    %ecx, %ecx              # rcx = index i = 0
.Lloop:
        cmpq    %rdi, %rcx              # i < n ?
        jge     .Ldone
        movq    (%rsi,%rcx,8), %r8      # r8 = a[i]
        addq    %r8, %rax               # rax += a[i]  (wrapping 64-bit add)
        movq    %rax, (%rdx,%rcx,8)     # out[i] = rax
        incq    %rcx
        jmp     .Lloop
.Ldone:
        ret
        .size prefix_sum, .-prefix_sum
