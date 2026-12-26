# double nrm2(long n, const double *x)
# Returns sqrt(sum over i of x[i]^2).
#
# The result must match a naive reference
#     double s = 0.0;
#     for (i = 0; i < n; i++) s += x[i] * x[i];
#     return sqrt(s);
# bit-for-bit, so the accumulation is done strictly sequentially,
# one element at a time, with ordinary (non-FMA) double operations
# and a correctly-rounded square root. No re-association of the sum.
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64.

    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4
nrm2:
    # %rdi = n (at least 1), %rsi = x
    pxor    %xmm0, %xmm0          # acc = 0.0
    testq   %rdi, %rdi
    je      .Ldone                # safety: n == 0 -> sqrt(0)
.Lloop:
    movsd   (%rsi), %xmm1         # xmm1 = x[i]
    mulsd   %xmm1, %xmm1          # xmm1 = x[i] * x[i]
    addsd   %xmm1, %xmm0          # acc  = acc + x[i]*x[i]  (same order as C)
    addq    $8, %rsi
    subq    $1, %rdi
    jne     .Lloop
.Ldone:
    sqrtsd  %xmm0, %xmm0          # sqrt(acc), correctly rounded
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
