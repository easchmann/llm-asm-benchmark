# double dot(long n, const double *x, const double *y)
# Computes sum of x[i]*y[i] for i in 0..n-1.
#
# This version is deliberately conservative to be robust on any x86-64
# Linux machine: it uses only baseline SSE2 scalar instructions
# (movsd/mulsd/addsd), touches no stack (no red-zone writes), uses no
# YMM/AVX state, and performs the accumulation strictly sequentially,
# one product at a time, in index order. That guarantees the result is
# bit-for-bit identical to a straightforward C loop:
#
#     double s = 0.0;
#     for (long i = 0; i < n; i++) s += x[i] * y[i];
#
# The multiplication x[i]*y[i] itself is a single rounding, exactly like
# the C reference, so the final sum matches exactly.

    .text
    .globl dot
    .type  dot, @function
dot:
    # %rdi = n, %rsi = x, %rdx = y
    xorpd   %xmm0, %xmm0               # accumulator = 0.0

    test    %rdi, %rdi                 # nothing to do if n == 0
    jz      .Ldone

.Lloop:
    movsd   (%rsi), %xmm1              # xmm1 = x[i] (low 64 bits)
    mulsd   (%rdx), %xmm1              # xmm1 = x[i] * y[i]
    addsd   %xmm1, %xmm0               # acc += x[i] * y[i]
    add     $8, %rsi                   # next element of x
    add     $8, %rdx                   # next element of y
    dec     %rdi
    jnz     .Lloop

.Ldone:
    ret                                # result in xmm0
    .size  dot, .-dot
