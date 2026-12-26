/* dot: double dot(long n, const double *x, const double *y)
 *
 * System V x86-64: n = %rdi, x = %rsi, y = %rdx
 * Returns the dot product in %xmm0 (low 64 bits).
 *
 * Uses AVX2 (256-bit) for bulk work, AVX (128-bit) scalar for the tail.
 * No calls, no AVX-512.  Unaligned loads (vmovupd) are used, so x/y need
 * no particular alignment.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4

dot:
        /* Four independent 256-bit accumulators (reduce loop-carried FP
         * latency) plus a scalar accumulator for the leftover elements. */
        vpxor   %ymm0, %ymm0, %ymm0             /* acc0 */
        vpxor   %ymm1, %ymm1, %ymm1             /* acc1 */
        vpxor   %ymm2, %ymm2, %ymm2             /* acc2 */
        vpxor   %ymm3, %ymm3, %ymm3             /* acc3 */
        vxorpd  %xmm10, %xmm10, %xmm10          /* scalar tail acc */

        movq    %rdi, %rcx
        shrq    $4, %rcx                        /* n / 16  -> blocks of 16 */
        jz      .Lrest

        .p2align 4
.Lbig:                                          /* process 16 doubles */
        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm4
        vmulpd  32(%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rsi), %ymm4
        vmulpd  64(%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rsi), %ymm4
        vmulpd  96(%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rcx
        jnz     .Lbig

.Lrest:                                         /* remaining = n & 15  (0..15) */
        movq    %rdi, %rcx
        andq    $15, %rcx
        cmpq    $4, %rcx
        jb      .Lscalar

        .p2align 4
.Lmid:                                          /* process 4 doubles */
        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lmid

.Lscalar:                                       /* 0..3 leftover elements */
        testq   %rcx, %rcx
        jz      .Lreduce

        .p2align 4
.Lsloop:
        vmovsd  (%rsi), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm10, %xmm10
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lsloop

.Lreduce:
        /* combine the four accumulators */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0             /* 4 partial sums */

        vextractf128 $1, %ymm0, %xmm1           /* hi 128 */
        vaddpd  %xmm1, %xmm0, %xmm0             /* 2 partial sums */
        vpermilpd $1, %xmm0, %xmm1              /* swap the two doubles */
        vaddpd  %xmm1, %xmm0, %xmm0             /* full vector sum in lane 0 */

        vaddsd  %xmm10, %xmm0, %xmm0            /* add scalar tail sum */
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
