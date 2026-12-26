    .text
    .globl dot
    .type  dot, @function

/* double dot(long n, const double *x, const double *y);
   System V AMD64:
     rdi = n, rsi = x, rdx = y
     result returned in xmm0 (SSE/AVX state untouched above xmm1 in terms of ymm;
     we use only SSE2 instructions so no upper-lane state is created). */

dot:
    /* Four SSE accumulators, each holds 2 doubles. */
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    /* Fast path only when n >= 8 */
    cmpq    $8, %rdi
    jl      .Ltail

    /* Process 8 doubles per iteration */
.Lbody:
    movupd  (%rsi),   %xmm4
    movupd  16(%rsi), %xmm5
    movupd  32(%rsi), %xmm6
    movupd  48(%rsi), %xmm7

    movupd  (%rdx),   %xmm8
    movupd  16(%rdx), %xmm9
    movupd  32(%rdx), %xmm10
    movupd  48(%rdx), %xmm11

    mulpd   %xmm8,  %xmm4
    mulpd   %xmm9,  %xmm5
    mulpd   %xmm10, %xmm6
    mulpd   %xmm11, %xmm7

    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1
    addpd   %xmm6, %xmm2
    addpd   %xmm7, %xmm3

    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8,  %rdi

    cmpq    $8, %rdi
    jge     .Lbody

.Ltail:
    /* Remaining 0..7 elements: scalar SSE2 loop.
       Accumulate into lane 0 of xmm0 (same lane that already holds the
       vector sums of indices 0, 8, 16, ...). It will be swept up in the
       final horizontal reduction. */
    testq   %rdi, %rdi
    jle     .Lreduce

.Lscalar:
    movsd   (%rsi), %xmm4
    movsd   (%rdx), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar

.Lreduce:
    /* Combine the four 2-wide accumulators into xmm0. */
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0

    /* Reduce the two doubles in xmm0 to a single scalar. */
    movhlps %xmm0, %xmm1       /* xmm1[0] = xmm0[1] */
    addsd   %xmm1, %xmm0       /* xmm0[0] = xmm0[0] + xmm0[1] */

    ret

    .size dot, .-dot
