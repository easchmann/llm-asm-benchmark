/* dot:  double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:  n -> %rdi,  x -> %rsi,  y -> %rdx
 *                      result returned in %xmm0
 *
 * Strategy:
 *   - 4 x 4-wide AVX (256-bit) accumulators for blocks of 16 doubles
 *   - 1 x 4-wide AVX accumulator for blocks of 4 doubles
 *   - scalar tail (<= 3 elements) in a scalar accumulator
 *   - then a horizontal reduction of the vector accumulators
 * Uses only SSE2 / AVX / AVX2 instructions (no AVX-512) and calls nothing.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        /* zero the four 256-bit accumulators and the scalar tail */
        vpxor   %ymm0, %ymm0, %ymm0         /* acc0 */
        vpxor   %ymm1, %ymm1, %ymm1         /* acc1 */
        vpxor   %ymm2, %ymm2, %ymm2         /* acc2 */
        vpxor   %ymm3, %ymm3, %ymm3         /* acc3 */
        vpxor   %ymm4, %ymm4, %ymm4         /* scalar tail accumulator ( lane 0 ) */

        movq    %rdi, %rcx                  /* remaining element count */

        /* ---------------- 16 elements per iteration ---------------- */
        cmpq    $16, %rcx
        jb      .Ltry4

        .p2align 4
.Lloop16:
        vmovupd 0(%rsi),   %ymm8
        vmovupd 32(%rsi),  %ymm9
        vmovupd 64(%rsi),  %ymm10
        vmovupd 96(%rsi),  %ymm11
        vmovupd 0(%rdx),   %ymm12
        vmovupd 32(%rdx),  %ymm13
        vmovupd 64(%rdx),  %ymm14
        vmovupd 96(%rdx),  %ymm15

        vmulpd  %ymm12, %ymm8,  %ymm8       /* x[0..3] * y[0..3]    */
        vmulpd  %ymm13, %ymm9,  %ymm9
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm15, %ymm11, %ymm11

        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16,  %rcx
        cmpq    $16,  %rcx
        jae     .Lloop16

        /* ---------------- 4 elements per iteration ---------------- */
.Ltry4:
        cmpq    $4, %rcx
        jb      .Lscalar

        .p2align 4
.Lloop4:
        vmovupd 0(%rsi), %ymm8
        vmovupd 0(%rdx), %ymm9
        vmulpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4,  %rcx
        cmpq    $4,  %rcx
        jae     .Lloop4

        /* ---------------- up to 3 scalar elements ---------------- */
.Lscalar:
        testq   %rcx, %rcx
        jz      .Lreduce

        .p2align 4
.Lloop1:
        vmovsd  0(%rsi), %xmm5
        vmovsd  0(%rdx), %xmm6
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4          /* tail accumulator (lane 0 only) */
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rcx
        jnz     .Lloop1

        /* ---------------- horizontal reduction ---------------- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0          /* ymm0 = acc0+acc1+acc2+acc3 */
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm5        /* xmm5 = [a2, a3]            */
        vaddpd  %xmm5, %xmm0, %xmm0          /* xmm0 = [a0+a2, a1+a3]      */
        vunpckhpd %xmm0, %xmm0, %xmm5        /* xmm5[0] = a1+a3            */
        vaddsd  %xmm5, %xmm0, %xmm0          /* xmm0[0] = sum of 4 lanes   */
        vaddsd  %xmm4, %xmm0, %xmm0          /* + scalar tail              */

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
