/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 arguments:
 *   n : %rdi
 *   a : %xmm0
 *   x : %rsi
 *   y : %rdx
 *
 * Computes: y[i] = a * x[i] + y[i]  for i = 0 .. n-1
 * Uses AVX (256-bit, 4 doubles/vector); main loop unrolled x4.
 */
    .text
    .globl  axpy
    .type   axpy, @function
    .p2align 4
axpy:
    /* Broadcast a into all 4 lanes of %ymm0 (pure AVX form) */
    vmovddup        %xmm0, %xmm0            /* [a, a]          */
    vinsertf128     $1, %xmm0, %ymm0, %ymm0 /* [a, a, a, a]    */

    /* Main loop: 16 doubles per iteration */
    movq    %rdi, %rcx
    shrq    $4, %rcx                        /* n / 16 blocks */
    je      .Lsetup4
    .p2align 4
.Lloop16:
    vmovupd    (%rsi), %ymm1
    vmovupd  32(%rsi), %ymm2
    vmovupd  64(%rsi), %ymm3
    vmovupd  96(%rsi), %ymm4
    vmulpd  %ymm0, %ymm1, %ymm1             /* a * x */
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd    (%rdx), %ymm1, %ymm1          /* + y   */
    vaddpd  32(%rdx), %ymm2, %ymm2
    vaddpd  64(%rdx), %ymm3, %ymm3
    vaddpd  96(%rdx), %ymm4, %ymm4
    vmovupd %ymm1,    (%rdx)
    vmovupd %ymm2,  32(%rdx)
    vmovupd %ymm3,  64(%rdx)
    vmovupd %ymm4,  96(%rdx)
    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rcx
    jne     .Lloop16

.Lsetup4:
    /* Leftover 4-wide vectors: (n & 15) >> 2 ; leftover scalars: n & 3 */
    movq    %rdi, %rcx
    andq    $15, %rcx
    shrq    $2, %rcx
    andq    $3, %rdi
    testq   %rcx, %rcx
    je      .Lsetup1
.Lloop4:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lloop4

.Lsetup1:
    testq   %rdi, %rdi
    je      .Ldone
.Lloop1:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1             /* low lane of xmm0 is a */
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lloop1

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
