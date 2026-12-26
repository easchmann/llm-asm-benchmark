/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = x
 *   rdx = y
 *   return value in xmm0
 *
 * Uses AVX (256-bit) for the main loop, scalars for the remainder.
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    /* ymm0 = running vector accumulator, initialized to zero */
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %rdi, %rax          /* rax = remaining element count */

    /* Main loop: process 4 doubles per iteration while count >= 4 */
    cmpq    $4, %rax
    jb      .Ltail

.Lloop:
    vmovupd (%rsi), %ymm2       /* load 4 doubles from x */
    vmulpd  (%rdx), %ymm2, %ymm1  /* elementwise multiply with y */
    vaddpd  %ymm1, %ymm0, %ymm0   /* accumulate */
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lloop

.Ltail:
    /* Handle remaining 0..3 elements one at a time */
    testq   %rax, %rax
    jz      .Lreduce

.Ltail_loop:
    vmovsd  (%rsi), %xmm1       /* load one double from x */
    vmulsd  (%rdx), %xmm1, %xmm1  /* multiply by corresponding y element */
    vaddsd  %xmm1, %xmm0, %xmm0   /* accumulate (low lane of ymm0) */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .Ltail_loop

.Lreduce:
    /* Horizontal add of the 4 lanes of ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = upper two doubles */
    vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = [a0+a2, a1+a3] */
    vpermilpd $1, %xmm0, %xmm1      /* xmm1 = [a1+a3, a0+a2] */
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = dot product */

    vzeroupper
    ret

    .size   dot, .-dot
