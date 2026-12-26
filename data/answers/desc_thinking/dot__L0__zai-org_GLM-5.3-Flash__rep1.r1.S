# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return in xmm0.
# Accumulates strictly sequentially in the same order as the C loop
# so the rounding matches the reference bit-exactly.

    .text
    .globl  dot
    .type   dot, @function
dot:
    # s = 0.0
    vxorpd  %xmm0, %xmm0, %xmm0          # xmm0 = accumulator

.Lloop:
    testq   %rdi, %rdi                   # i < n ?
    jle     .Ldone
    vmovsd  (%rsi), %xmm1                # xmm1 = x[i]
    vmulsd  (%rdx), %xmm1, %xmm1         # xmm1 = x[i] * y[i]  (rounded to double)
    vaddsd  %xmm1, %xmm0, %xmm0          # s += x[i] * y[i]    (in loop order)
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rdi
    jmp     .Lloop

.Ldone:
    vzeroupper
    ret

    .size   dot, .-dot
