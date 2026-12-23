/*
 * double dot(long n, const double *x, const double *y)
 *
 * x86-64, GNU assembler (AT&T syntax), System V AMD64 ABI (Linux):
 *     %rdi = n   (long, n >= 1)
 *     %rsi = x   (const double *, n elements)
 *     %rdx = y   (const double *, n elements)
 *     result  -> %xmm0
 *
 * Vectorized with AVX (256-bit).  No AVX-512, no FMA, no calls,
 * nothing callee-saved is touched (only caller-saved regs).
 *
 * Strategy (n fully dynamic, no alignment assumptions; all vector
 * loads use unaligned moves):
 *   1. main loop:   16 doubles/iteration with 4 independent
 *                   accumulators (ymm0..ymm3) to hide add latency
 *   2. 4-wide tail: remaining blocks of 4 doubles
 *   3. scalar tail: remaining 1..3 doubles
 *   4. horizontal reduction of accumulators + scalar tail
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        /* zero vector accumulators ymm0..ymm3 and scalar accumulator xmm6 */
        vpxor   %xmm0, %xmm0, %xmm0
        vpxor   %xmm1, %xmm1, %xmm1
        vpxor   %xmm2, %xmm2, %xmm2
        vpxor   %xmm3, %xmm3, %xmm3
        vpxor   %xmm6, %xmm6, %xmm6

        /* split n:  %r8 = n / 16  (16-element blocks)
                     %rdi = n & 15 (elements left over)            */
        movq    %rdi, %r8
        andl    $15,  %edi
        shrq    $4,   %r8
        testq   %r8,  %r8
        je      .Lblocks4

        /* ------------------- main loop: 16 doubles ------------------- */
        .p2align 4
.Lloop16:
        vmovupd    0(%rsi),  %ymm4
        vmulpd     0(%rdx),  %ymm4, %ymm4
        vaddpd     %ymm4, %ymm0, %ymm0

        vmovupd    32(%rsi), %ymm4
        vmulpd     32(%rdx), %ymm4, %ymm4
        vaddpd     %ymm4, %ymm1, %ymm1

        vmovupd    64(%rsi), %ymm4
        vmulpd     64(%rdx), %ymm4, %ymm4
        vaddpd     %ymm4, %ymm2, %ymm2

        vmovupd    96(%rsi), %ymm4
        vmulpd     96(%rdx), %ymm4, %ymm4
        vaddpd     %ymm4, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $1,   %r8
        jne     .Lloop16

.Lblocks4:
        /* remaining 0..15 elements: %r9 = /4, %rdi = &3 */
        movq    %rdi, %r9
        andl    $3,   %edi
        shrq    $2,   %r9
        testq   %r9,  %r9
        je      .Lscalar

        /* ------------------- 4-wide tail loop ------------------- */
        .p2align 4
.Lloop4:
        vmovupd    (%rsi), %ymm4
        vmulpd     (%rdx), %ymm4, %ymm4
        vaddpd     %ymm4, %ymm0, %ymm0
        addq    $32,  %rsi
        addq    $32,  %rdx
        subq    $1,   %r9
        jne     .Lloop4

.Lscalar:
        /* remaining 0..3 elements: plain scalar FMA-free multiply-add */
        testq   %rdi, %rdi
        je      .Lreduce

.Lloop_scalar:
        vmovsd  (%rsi), %xmm5
        vmulsd  (%rdx), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        addq    $8,   %rsi
        addq    $8,   %rdx
        subq    $1,   %rdi
        jne     .Lloop_scalar

.Lreduce:
        /* horizontal reduction of ymm0..ymm3 down to a scalar in xmm0 */
        vaddpd       %ymm1, %ymm0, %ymm0
        vaddpd       %ymm3, %ymm2, %ymm2
        vaddpd       %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd       %xmm1, %xmm0, %xmm0
        vpermilpd    $1, %xmm0, %xmm1
        vaddsd       %xmm1, %xmm0, %xmm0

        /* add the scalar-tail partial sum, clear AVX state, return */
        vaddsd       %xmm6, %xmm0, %xmm0
        vzeroupper
        ret

        .size   dot, .-dot
