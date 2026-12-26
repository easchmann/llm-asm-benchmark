/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:
 *   %rdi = n, %rsi = x, %rdx = y, result returned in %xmm0
 *
 * Strategy:
 *   - main loop: 16 elements/iteration with 4 independent 256-bit (AVX)
 *     accumulators, to keep 8 load ports busy and break the FP add chain
 *   - tail: groups of 4 elements (AVX), then scalar elements (SSE2)
 *   - final horizontal reduction of the vector accumulators
 *
 * Only caller-saved registers are used; no calls are made.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4

dot:
        vxorps  %ymm0, %ymm0, %ymm0          /* accumulator 0 */
        vxorps  %ymm1, %ymm1, %ymm1          /* accumulator 1 */
        vxorps  %ymm2, %ymm2, %ymm2          /* accumulator 2 */
        vxorps  %ymm3, %ymm3, %ymm3          /* accumulator 3 */

        movq    %rdi, %rax
        shrq    $4, %rax                      /* n / 16  */
        movq    %rdi, %rcx
        andq    $15, %rcx                     /* n % 16  */

        testq   %rax, %rax
        je      .Ltail16

        .p2align 4
.Lloop16:
        vmovupd (%rsi),      %ymm4
        vmovupd 32(%rsi),    %ymm5
        vmovupd 64(%rsi),    %ymm6
        vmovupd 96(%rsi),    %ymm7

        vmovupd (%rdx),      %ymm8
        vmovupd 32(%rdx),    %ymm9
        vmovupd 64(%rdx),    %ymm10
        vmovupd 96(%rdx),    %ymm11

        vmulpd  %ymm8,  %ymm4, %ymm4
        vmulpd  %ymm9,  %ymm5, %ymm5
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm11, %ymm7, %ymm7

        vaddpd  %ymm4,  %ymm0, %ymm0
        vaddpd  %ymm5,  %ymm1, %ymm1
        vaddpd  %ymm6,  %ymm2, %ymm2
        vaddpd  %ymm7,  %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rax
        jne     .Lloop16

.Ltail16:
        movq    %rcx, %rax
        shrq    $2, %rax                      /* remaining elements / 4 */
        je      .Lscalar

        .p2align 4
.Lloop4:
        vmovupd (%rsi), %ymm4
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rax
        jne     .Lloop4

.Lscalar:
        andq    $3, %rcx                      /* remaining elements: 0..3 */
        vxorps  %xmm12, %xmm12, %xmm12        /* scalar tail accumulator */
        je      .Lreduce

        .p2align 4
.Lloop1:
        vmovsd  (%rsi), %xmm4
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm12, %xmm12         /* keeps vector accs intact */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jne     .Lloop1

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0           /* 4 partial sums in ymm0  */

        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0           /* 2 partial sums in xmm0  */

        vpermilpd $1, %xmm0, %xmm1            /* same but SIMD order key */
        vaddsd  %xmm1, %xmm0, %xmm0           /* vector horizontal sum   */

        vaddsd  %xmm12, %xmm0, %xmm0          /* add scalar tail         */

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
