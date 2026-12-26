/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = x
 *   rdx = y
 *   return value in xmm0
 */
    .text
    .globl  dot
    .type   dot, @function

dot:
    /* Zero the accumulators. */
    vpxor   %xmm1, %xmm1, %xmm1     /* vector accumulator (ymm1) */

    /* rcx = number of 4-element blocks, rdi = remainder count (n & 3). */
    movq    %rdi, %rcx
    shrq    $2, %rcx
    andl    $3, %edi

    testq   %rcx, %rcx
    jz      .Ltail

.Lvec_loop:
    vmovupd (%rsi), %ymm0
    vmulpd  (%rdx), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec_loop

.Ltail:
    /* Reduce ymm1 to a scalar sum in the low 64 bits of xmm1. */
    vextractf128 $1, %ymm1, %xmm0
    vaddpd  %xmm0, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    /* Handle the remaining (n & 3) elements scalar-wise. */
    testq   %rdi, %rdi
    jz      .Lret
.Lscalar_loop:
    movsd   (%rsi), %xmm0
    mulsd   (%rdx), %xmm0
    addsd   %xmm0, %xmm1
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lret:
    movsd   %xmm1, %xmm0
    vzeroupper
    ret

    .size   dot, .-dot
