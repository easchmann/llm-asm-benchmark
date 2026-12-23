#  double nrm2(long n, const double *x)
#
#      double s = 0.0;
#      for (long i = 0; i < n; i++)
#          s += x[i] * x[i];
#      return sqrt(s);
#
# System V AMD64:  n -> %rdi (long),  x -> %rsi (const double *)
#                  result -> %xmm0 (double)
#
# The additions must be performed strictly left-to-right: even though every
# term x[i]*x[i] is non-negative, rounding still depends on the order in which
# partial sums are combined.  Only if the accumulation order matches the C
# snippet exactly is the result reproducible (e.g. for large intermediate
# sums a 1 ulp difference in the sum is visible in the sqrt).  Hence the loop
# is kept fully sequential: one multiply and one add per element, in order.
# VEX-encoded SSE2 class instructions only, so no state issues and no need
# for vzeroupper.

    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4

nrm2:
    vxorpd  %xmm0, %xmm0, %xmm0      # s = 0.0
    movq    %rdi, %rcx               # loop counter = n  (n >= 1)
    xorl    %eax, %eax               # i = 0

    .p2align 4
.Lloop:
    vmovsd  (%rsi,%rax,8), %xmm1     # t = x[i]
    vmulsd  %xmm1, %xmm1, %xmm1      # t = x[i] * x[i]   (correctly rounded)
    vaddsd  %xmm1, %xmm0, %xmm0      # s = s + t         (in the C order)
    addq    $1, %rax
    decq    %rcx
    jnz     .Lloop

    vsqrtsd %xmm0, %xmm0, %xmm0      # return sqrt(s)
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
