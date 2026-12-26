# The previous version accumulated products into four SIMD lanes and reduced
# at the end. That reorders the additions relative to the straightforward
# left-to-right summation, which changes the rounding and can produce large
# absolute errors when there is cancellation or big-magnitude data.
#
# The fix: accumulate sequentially, one element at a time, exactly like the
# reference loop `s += x[i] * y[i]`, so every rounding matches.

# double dot(long n, const double *x, const double *y)
# System V AMD64: n = rdi, x = rsi, y = rdx, return in xmm0
# Uses SSE2 only (no AVX-512, no FMA contraction, no reassociation).

    .text
    .globl  dot
    .type   dot, @function
dot:
    # accumulator = 0.0
    xorpd   %xmm0, %xmm0

    # i = 0
    xorl    %eax, %eax

.Lloop:
    # if (i >= n) done
    cmpq    %rdi, %rax
    jae     .Ldone

    # xmm1 = x[i]
    movsd   (%rsi,%rax,8), %xmm1
    # xmm1 = x[i] * y[i]
    mulsd   (%rdx,%rax,8), %xmm1
    # acc += product   (sequential, same order as a naive C loop)
    addsd   %xmm1, %xmm0

    incq    %rax
    jmp     .Lloop

.Ldone:
    ret

.Lsize_dot:
    .size   dot, .Lsize_dot-dot
```
