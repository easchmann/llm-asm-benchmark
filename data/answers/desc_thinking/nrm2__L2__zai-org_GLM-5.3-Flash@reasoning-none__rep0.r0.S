/* call-id: 715053 */
/*
 * double nrm2(long n, const double *x);
 *
 * Returns the Euclidean norm  ||x||_2 = sqrt(x[0]^2 + x[1]^2 + ... + x[n-1]^2).
 *
 * System V x86-64 (Linux) calling convention:
 *     n  -> %rdi
 *     x  -> %rsi
 *     return value -> %xmm0 (double)
 *
 * Strategy: accumulate squares in two 4-lane AVX accumulators (8 doubles per
 * iteration for loop-level parallelism), handle one extra 4-lane block, do a
 * horizontal reduction, then a scalar loop for the 0..3 remaining elements,
 * and finally sqrt.  All loads are unaligned-capable, so no alignment of x
 * is assumed; the count is taken entirely from the runtime argument.
 * Only SSE2/AVX instructions are used, no calls, no AVX-512.
 */
        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        endbr64
        vpxor   %xmm2, %xmm2, %xmm2     /* acc0 (ymm2) = 0 */
        vpxor   %xmm3, %xmm3, %xmm3     /* acc1 (ymm3) = 0 */

        /* ---- main loop: 8 doubles per iteration ---- */
        cmpq    $8, %rdi
        jb      .Ltail4
.Lloop8:
        vmovupd (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmulpd  %ymm4, %ymm4, %ymm4     /* ymm4 = x^2 */
        vmulpd  %ymm5, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm2, %ymm2     /* acc0 += x^2 */
        vaddpd  %ymm5, %ymm3, %ymm3     /* acc1 += x^2 */
        addq    $64, %rsi
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Lloop8

        /* ---- one more 4-double block, if any remain ---- */
.Ltail4:
        cmpq    $4, %rdi
        jb      .Lreduce_vec
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $32, %rsi
        subq    $4, %rdi

        /* ---- horizontal reduction of the two vector accumulators ---- */
.Lreduce_vec:
        vaddpd  %ymm3, %ymm2, %ymm2     /* lane-wise acc0 + acc1: {t0,t1,t2,t3} */
        vextractf128 $0x1, %ymm2, %xmm3 /* xmm3 = {t2, t3} */
        vaddpd  %xmm3, %xmm2, %xmm2     /* xmm2 = {t0+t2, t1+t3} */
        vunpckhpd %xmm2, %xmm2, %xmm3   /* xmm3 = {t1+t3, t1+t3} */
        vaddsd  %xmm3, %xmm2, %xmm2     /* xmm2[0] = complete sum of squares */

        /* ---- scalar tail: 0..3 remaining elements ---- */
        testq   %rdi, %rdi
        jz      .Ldone
.Lscalar:
        vmovsd  (%rsi), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        addq    $8, %rsi
        subq    $1, %rdi
        jnz     .Lscalar

.Ldone:
        sqrtsd  %xmm2, %xmm0            /* result = sqrt(sum of squares) */
        ret
        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
