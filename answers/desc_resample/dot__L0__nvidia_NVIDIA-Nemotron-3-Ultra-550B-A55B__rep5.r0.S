/* dot.S - AVX2 implementation of double dot(long n, const double *x, const double *y) */
#include <linux/unistd.h>
#include <asm/unistd.h>

.section .text
.global dot
.type dot, @function

dot:
    /* Arguments:
     *   rdi = n (long)
     *   rsi = x (const double *)
     *   rdx = y (const double *)
     * Return: xmm0 = double result
     */

    mov     %rdi, %rcx            /* rcx = n */
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator 0 */
    vxorpd  %ymm1, %ymm1, %ymm1   /* accumulator 1 */
    vxorpd  %ymm2, %ymm2, %ymm2   /* accumulator 2 */
    vxorpd  %ymm3, %ymm3, %ymm3   /* accumulator 3 */

    cmp     $16, %rcx
    jl      .Lremainder           /* if n < 16, skip vector loop */

.Lvector_loop:
    /* Process 16 doubles (4 YMM registers) per iteration */
    vmovupd (%rsi), %ymm4         /* load x[0..3] */
    vfmadd231pd %ymm4, (%rdx), %ymm0   /* acc0 += x[0..3] * y[0..3] */

    vmovupd 32(%rsi), %ymm5       /* load x[4..7] */
    vfmadd231pd %ymm5, 32(%rdx), %ymm1 /* acc1 += x[4..7] * y[4..7] */

    vmovupd 64(%rsi), %ymm6       /* load x[8..11] */
    vfmadd231pd %ymm6, 64(%rdx), %ymm2 /* acc2 += x[8..11] * y[8..11] */

    vmovupd 96(%rsi), %ymm7       /* load x[12..15] */
    vfmadd231pd %ymm7, 96(%rdx), %ymm3 /* acc3 += x[12..15] * y[12..15] */

    add     $128, %rsi            /* advance x by 16 doubles = 128 bytes */
    add     $128, %rdx            /* advance y by 16 doubles = 128 bytes */
    sub     $16, %rcx             /* decrease count by 16 */
    cmp     $16, %rcx
    jge     .Lvector_loop

.Lremainder:
    /* Combine the four YMM accumulators into one XMM register */
    vaddpd  %ymm1, %ymm0, %ymm0   /* acc0 += acc1 */
    vaddpd  %ymm3, %ymm2, %ymm2   /* acc2 += acc3 */
    vaddpd  %ymm2, %ymm0, %ymm0   /* acc0 += acc2 */

    /* Horizontal sum of the 4 doubles in ymm0 (low 128 bits) */
    vextractf128 $1, %ymm0, %xmm1 /* high 128 bits -> xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0   /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0   /* pairwise add: xmm0[0]+xmm0[1], xmm0[2]+xmm0[3] */
    vhaddpd %xmm0, %xmm0, %xmm0   /* final sum in xmm0[0] */

    /* Scalar cleanup for remaining elements (0-15) */
    test    %rcx, %rcx
    jz      .Lreturn

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1         /* load x[i] */
    vmulsd  (%rdx), %xmm1, %xmm1  /* xmm1 = x[i] * y[i] */
    vaddsd  %xmm1, %xmm0, %xmm0   /* accumulate */
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Lreturn:
    ret

.size dot, .-dot
