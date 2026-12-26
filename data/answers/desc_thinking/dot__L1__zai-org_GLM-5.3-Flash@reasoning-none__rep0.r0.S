/* call-id: 212237 */
/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64: n -> %rdi, x -> %rsi, y -> %rdx, result -> xmm0.
 * Main loop uses AVX: 8 doubles per iteration with two 4-lane
 * accumulators, unaligned loads, then a horizontal reduction.
 * Remainder (n % 8) handled with scalar VEX-encoded SSE ops.
 * No FMA/AVX-512 used; only SSE2-level scalar math and AVX packed math.
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        /* zero the two vector accumulators (VEX-128 clears upper YMM halves) */
        vpxor   %xmm0, %xmm0, %xmm0
        vpxor   %xmm1, %xmm1, %xmm1

        /* %r8 = n / 8  (number of full 8-element blocks), %rdi = n % 8 */
        movq    %rdi, %r8
        shrq    $3, %r8
        andl    $7, %edi

        testq   %r8, %r8
        je      .Lreduce
.Lloop:
        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm4
        vmulpd  32(%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        addq    $64, %rsi
        addq    $64, %rdx
        decq    %r8
        jne     .Lloop

.Lreduce:
        /* horizontal sum of ymm0 : ymm1 -> scalar xmm0 */
        vaddpd      %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0
        vpermilpd   $1, %xmm0, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0

        /* scalar tail for the remaining n % 8 elements */
        testq   %rdi, %rdi
        je      .Ldone
.Ltail_loop:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Ltail_loop
.Ldone:
        vzeroupper
        ret
.Lend_dot:
        .size   dot, .Lend_dot - dot

        .section .note.GNU-stack,"",@progbits
