/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64:  n = %rdi, x = %rsi, y = %rdx, result in %xmm0.
 *
 * Vectorises with AVX2 (4 doubles per ymm), unrolled 4x (16 doubles per
 * inner iteration), then folds 4 partial sums down to one scalar result.
 * A scalar SSE2 tail (n % 4 elements) finishes the job.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 5
dot:
        /* zero the four vector accumulators (also clears xmm0) */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %rdi, %r8
        andq    $3, %r8                 /* r8 = n % 4  (scalar tail count) */

        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = n / 4 (4-wide vector steps)*/
        jz      .Ltail                  /* n < 4: pure scalar               */

        movq    %rcx, %r9
        shrq    $2, %r9                 /* r9 = groups of 16 doubles        */
        jz      .Lvec4

        .p2align 5
.Lloop16:
        vmovupd  0(%rsi),  %ymm4
        vmovupd 32(%rsi),  %ymm5
        vmovupd 64(%rsi),  %ymm6
        vmovupd 96(%rsi),  %ymm7

        vmulpd  0(%rdx),  %ymm4, %ymm4
        vmulpd 32(%rdx),  %ymm5, %ymm5
        vmulpd 64(%rdx),  %ymm6, %ymm6
        vmulpd 96(%rdx),  %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        decq    %r9
        jnz     .Lloop16

        andq    $3, %rcx                /* left over 4-double groups        */

        .p2align 4
.Lvec4:
        testq   %rcx, %rcx
        je      .Lreduce

.Lloop4:
        vmovupd (%rsi), %ymm4
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lloop4

.Lreduce:
        /* combine the four partial sums */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        /* horizontal reduction of xmm0 */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd   %xmm1, %xmm0, %xmm0          /* lane0 = e0+e2, lane1 = e1+e3 */
        vpermilpd $1, %xmm0, %xmm1            /* swap the two doubles         */
        vaddpd   %xmm1, %xmm0, %xmm0          /* lane0 = sum of all four      */

.Ltail:
        testq   %r8, %r8
        je      .Ldone
        vpxor   %xmm2, %xmm2, %xmm2           /* scalar partial sum           */

.Lloop1:
        vmovsd  (%rsi), %xmm3
        vmulsd  (%rdx), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jnz     .Lloop1

        vaddsd  %xmm2, %xmm0, %xmm0

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
