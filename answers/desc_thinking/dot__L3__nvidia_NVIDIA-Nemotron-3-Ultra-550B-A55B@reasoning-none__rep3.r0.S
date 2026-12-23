#include <stdint.h>

/*
 * double dot(long n, const double *x, const double *y)
 *
 * Computes the dot product of two double-precision vectors x and y of length n.
 * Returns sum_{i=0}^{n-1} x[i] * y[i].
 *
 * Calling convention (System V AMD64 ABI):
 *   rdi = n (long)
 *   rsi = x (const double *)
 *   rdx = y (const double *)
 *   xmm0 = return value (double)
 */
.global dot
.type dot, @function
.align 16

dot:
    /* Prologue */
    pushq   %rbp
    movq    %rsp, %rbp

    /* Registers:
     *   %rdi = n (remaining count)
     *   %rsi = pointer to x
     *   %rdx = pointer to y
     *   %xmm0 = accumulator (scalar)
     *   %ymm1-%ymm4 = vector accumulators
     */

    /* Initialize accumulators to zero */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %xmm0, %xmm0, %xmm0      /* scalar accumulator */

    /* Check if n < 4 to skip vectorized loop */
    cmpq    $4, %rdi
    jl      .L_scalar_loop

.L_vector_loop:
    /* Process 4 doubles (256 bits) per iteration using 4 independent accumulators */
    vmovupd (%rsi), %ymm5           /* load 4 doubles from x */
    vmovupd (%rdx), %ymm6           /* load 4 doubles from y */
    vmulpd  %ymm6, %ymm5, %ymm5     /* multiply x * y */
    vaddpd  %ymm5, %ymm1, %ymm1     /* accumulate into ymm1 */

    vmovupd 32(%rsi), %ymm5         /* load next 4 doubles from x */
    vmovupd 32(%rdx), %ymm6         /* load next 4 doubles from y */
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     /* accumulate into ymm2 */

    vmovupd 64(%rsi), %ymm5
    vmovupd 64(%rdx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3     /* accumulate into ymm3 */

    vmovupd 96(%rsi), %ymm5
    vmovupd 96(%rdx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4     /* accumulate into ymm4 */

    addq    $16, %rsi               /* advance x pointer by 16 doubles (128 bytes) */
    addq    $16, %rdx               /* advance y pointer by 16 doubles */
    subq    $16, %rdi               /* decrement count by 16 */
    cmpq    $16, %rdi
    jge     .L_vector_loop

    /* Combine the 4 vector accumulators into ymm1 */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1

    /* Horizontal sum of ymm1 (4 doubles) -> xmm0 */
    vextractf128 $1, %ymm1, %xmm2   /* high 128 bits -> xmm2 */
    vaddpd  %xmm2, %xmm1, %xmm1     /* add high to low */
    vhaddpd %xmm1, %xmm1, %xmm1     /* horizontal add: xmm1[0]+xmm1[1] -> xmm1[0] */
    vaddsd  %xmm1, %xmm0, %xmm0     /* add to scalar accumulator */

.L_scalar_loop:
    /* Process remaining elements (0-15) one by one */
    testq   %rdi, %rdi
    jz      .L_done

    vmovsd  (%rsi), %xmm1           /* load x[i] */
    vmulsd  (%rdx), %xmm1, %xmm1    /* multiply by y[i] */
    vaddsd  %xmm1, %xmm0, %xmm0     /* accumulate */

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .L_scalar_loop

.L_done:
    /* Epilogue: result already in xmm0 */
    vzeroupper                      /* clean upper YMM state for ABI compliance */
    popq    %rbp
    ret

.size dot, .-dot
