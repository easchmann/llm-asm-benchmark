/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:  rdi = n, rsi = x, rdx = y   ->   result in xmm0
 *
 * Only SSE2 / AVX / AVX2 instructions are used (no FMA, no AVX-512),
 * no calls are made, and every load stays inside [x, x+n) / [y, y+n).
 *
 * n >= 1, arbitrary runtime value.
 */

    .text
    .globl  dot
    .type   dot, @function
dot:
    /* four independent vector accumulators */
    vxorpd  %ymm0,  %ymm0,  %ymm0          /* acc0 */
    vxorpd  %ymm1,  %ymm1,  %ymm1          /* acc1 */
    vxorpd  %ymm2,  %ymm2,  %ymm2          /* acc2 */
    vxorpd  %ymm3,  %ymm3,  %ymm3          /* acc3 */
    vxorpd  %ymm10, %ymm10, %ymm10         /* scalar tail sum */

    movq    %rdi, %rcx                      /* remaining elements */

    /* ---- main loop: 32 doubles (256 bytes) per iteration ---- */
    cmpq    $32, %rcx
    jb      .L_rem

    .p2align 4
.L_big:
    vmovupd             (%rdx), %ymm4
    vmulpd              (%rsi), %ymm4, %ymm4
    vaddpd              %ymm4,  %ymm0, %ymm0

    vmovupd         32(%rdx), %ymm5
    vmulpd          32(%rsi), %ymm5, %ymm5
    vaddpd              %ymm5,  %ymm1, %ymm1

    vmovupd         64(%rdx), %ymm6
    vmulpd          64(%rsi), %ymm6, %ymm6
    vaddpd              %ymm6,  %ymm2, %ymm2

    vmovupd         96(%rdx), %ymm7
    vmulpd          96(%rsi), %ymm7, %ymm7
    vaddpd              %ymm7,  %ymm3, %ymm3

    addq    $256, %rsi
    addq    $256, %rdx
    subq    $32,  %rcx
    cmpq    $32,  %rcx
    jae     .L_big

.L_rem:
    /* ---- middle loop: 8 doubles (64 bytes) per iteration ---- */
    cmpq    $8, %rcx
    jb      .L_tail

    .p2align 4
.L_mid:
    vmovupd             (%rdx), %ymm4
    vmulpd              (%rsi), %ymm4, %ymm4
    vaddpd              %ymm4,  %ymm0, %ymm0
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8,  %rcx
    cmpq    $8,  %rcx
    jae     .L_mid

.L_tail:
    /* ---- last 0..7 elements: scalar ---- */
    testq   %rcx, %rcx
    jz      .L_reduce

.L_scalar:
    vmovsd              (%rsi), %xmm4
    vmulsd              (%rdx), %xmm4, %xmm4
    vaddsd              %xmm4, %xmm10, %xmm10
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_scalar

.L_reduce:
    /* vertical reduction of the four accumulators */
    vaddpd              %ymm1,  %ymm0, %ymm0
    vaddpd              %ymm3,  %ymm2, %ymm2
    vaddpd              %ymm2,  %ymm0, %ymm0      /* 8 partial sums */

    /* horizontal reduction */
    vextractf128        $1, %ymm0, %xmm1          /* high 128 bits    */
    vaddpd              %xmm1, %xmm0, %xmm0       /* 4 sums  [a b c d]*/
    vpermilpd           $1,  %xmm0, %xmm1         /* swap pairs       */
    vaddpd              %xmm1, %xmm0, %xmm0       /* 2 sums           */
    vmovhlps            %xmm0, %xmm0, %xmm1       /* high double      */
    vaddsd              %xmm1, %xmm0, %xmm0       /* full sum         */
    vaddsd              %xmm10, %xmm0, %xmm0      /* + scalar tail    */

    vzeroupper
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
