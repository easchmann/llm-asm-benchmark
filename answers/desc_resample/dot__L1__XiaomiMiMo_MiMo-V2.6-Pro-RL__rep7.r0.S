/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:  n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
 *
 * Strategy:
 *   - main loop: 16 elements per iteration (4 x 4-wide AVX2 vectors),
 *     4 independent accumulators to hide add latency;
 *   - second loop: 4 elements per iteration;
 *   - everything is reduced and the last 0..3 elements are added in order
 *     with scalar SSE2.
 *
 * Uses only SSE2 / AVX / AVX2 (no FMA, no AVX-512) and calls nothing.
 */
        .text
        .globl  dot
        .type   dot, @function
dot:
        .cfi_startproc

        vxorpd  %ymm0, %ymm0, %ymm0            /* accumulator 0 */
        vxorpd  %ymm1, %ymm1, %ymm1            /* accumulator 1 */
        vxorpd  %ymm2, %ymm2, %ymm2            /* accumulator 2 */
        vxorpd  %ymm3, %ymm3, %ymm3            /* accumulator 3 */

        movq    %rdi, %rcx                      /* rcx = remaining elements */

        cmpq    $16, %rcx
        jb      .Llt16

        .p2align 4
.Lloop16:
        vmovupd (%rsi),        %ymm4
        vmovupd 32(%rsi),      %ymm5
        vmovupd 64(%rsi),      %ymm6
        vmovupd 96(%rsi),      %ymm7

        vmulpd  (%rdx),        %ymm4, %ymm8
        vmulpd  32(%rdx),      %ymm5, %ymm9
        vmulpd  64(%rdx),      %ymm6, %ymm10
        vmulpd  96(%rdx),      %ymm7, %ymm11

        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16,  %rcx
        cmpq    $16,  %rcx
        jae     .Lloop16

.Llt16:
        /* fold the four accumulators into ymm0 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0

        cmpq    $4, %rcx
        jb      .Llt4

        .p2align 4
.Lloop4:
        vmovupd (%rsi),   %ymm4
        vmulpd  (%rdx),   %ymm4, %ymm4
        vaddpd  %ymm4,    %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4,  %rcx
        cmpq    $4,  %rcx
        jae     .Lloop4

.Llt4:
        /* reduce 4-wide accumulator to a scalar in xmm0 (lane 0) */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd   %xmm1, %xmm0, %xmm0            /* low 2 + high 2 */
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0            /* final scalar sum */

        /* tail: at most 3 elements left */
        testq   %rcx, %rcx
        jz      .Ldone
.Ltail:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1,  %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ltail

.Ldone:
        vzeroupper
        ret
        .cfi_endproc

        .size   dot, .-dot

        .section        .note.GNU-stack,"",@progbits
