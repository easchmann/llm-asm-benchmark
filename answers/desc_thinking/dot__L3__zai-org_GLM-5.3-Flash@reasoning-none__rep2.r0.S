/* call-id: 600875 */
/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 calling convention:
 *   %rdi = n, %rsi = x, %rdx = y, result returned in %xmm0.
 *
 * AVX main loop processes 16 doubles per iteration with four independent
 * 256-bit accumulators; the remainder (n mod 16) is handled with a scalar
 * loop; a final horizontal reduction produces the result.
 * All vector loads use vmovupd (no alignment assumptions on x or y).
 * Clobbers only caller-saved registers: %rdi, %rsi, %rdx, %xmm0-%xmm5.
 */

    .text
    .globl  dot
    .type   dot, @function
dot:
    /* Zero the four vector accumulators.
       Zeroing an XMM register with a VEX instruction clears the whole YMM. */
    vpxor   %xmm0, %xmm0, %xmm0        /* acc0 */
    vpxor   %xmm1, %xmm1, %xmm1        /* acc1 */
    vpxor   %xmm2, %xmm2, %xmm2        /* acc2 */
    vpxor   %xmm3, %xmm3, %xmm3        /* acc3 */

    cmp     $16, %rdi
    jb      .Ltail

.Lblock:                               /* 16 doubles per iteration */
    vmovupd  (%rsi),      %ymm4
    vmovupd  (%rdx),      %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi),     %ymm4
    vmovupd 32(%rdx),     %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi),     %ymm4
    vmovupd 64(%rdx),     %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi),     %ymm4
    vmovupd 96(%rdx),     %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm3, %ymm3

    add     $128, %rsi
    add     $128, %rdx
    sub     $16,  %rdi
    cmp     $16,  %rdi
    jae     .Lblock

.Ltail:
    /* Scalar remainder loop, %rdi in [0, 15]. */
    vpxor   %xmm5, %xmm5, %xmm5        /* scalar partial-sum accumulator */
    test    %rdi, %rdi
    jz      .Lhsum
.Ltail_loop:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Ltail_loop

.Lhsum:
    /* Combine the four vector accumulators. */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    /* Reduce 256 -> 128 bits: add high lane to low lane. */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0         /* [s0+s2, s1+s3] */
    /* Reduce 128 -> 64 bits. */
    vpermilpd $1, %xmm0, %xmm1          /* low element = upper element */
    vaddsd  %xmm1, %xmm0, %xmm0
    /* Add the scalar tail partial sum. */
    vaddsd  %xmm5, %xmm0, %xmm0
    ret

.size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
