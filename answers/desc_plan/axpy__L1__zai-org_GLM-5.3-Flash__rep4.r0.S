/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 *   y[i] = a * x[i] + y[i]   for i = 0 .. n-1
 *
 * System V AMD64:  rdi = n, xmm0 = a, rsi = x, rdx = y
 * Uses AVX for the 4-wide vector loop, SSE2 for a scalar tail.
 * No callee-saved registers are touched; no stack frame; no calls.
 */
    .text
    .globl axpy
    .type   axpy, @function
axpy:
    /* r8 = n & 3  (tail element count, 0..3) */
    movq    %rdi, %r8
    andq    $3, %r8

    /* rdi = n >> 2 (number of full 4-double vector blocks) */
    shrq    $2, %rdi

    /* Vector loop: process floor(n/4) blocks of 4 doubles. */
    testq   %rdi, %rdi
    je      .Ltail

    /* Broadcast a into all four 64-bit lanes of ymm0.
     * The low 64 bits remain a, so xmm0 is still valid for the tail. */
    vbroadcastsd %xmm0, %ymm0

.Lvec_loop:
    vmovupd (%rsi), %ymm1          /* load x[4k..4k+3] (unaligned OK)  */
    vmulpd  %ymm0, %ymm1, %ymm1    /* multiply by broadcast(a)         */
    vaddpd  (%rdx), %ymm1, %ymm1   /* add y[4k..4k+3]                  */
    vmovupd %ymm1, (%rdx)          /* store result back to y           */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rdi
    jne     .Lvec_loop

.Ltail:
    /* Scalar tail: process the last (n & 3) elements, one at a time. */
    testq   %r8, %r8
    je      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1          /* load x[i]                        */
    mulsd   %xmm0, %xmm1           /* multiply by a                    */
    addsd   (%rdx), %xmm1          /* add y[i]                         */
    movsd   %xmm1, (%rdx)          /* store result back to y           */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy
