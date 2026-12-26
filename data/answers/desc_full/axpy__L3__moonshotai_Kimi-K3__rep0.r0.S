/* void axpy(long n, double a, const double *x, double *y)
 *
 * Computes: y[i] = a * x[i] + y[i]   for i = 0 .. n-1
 *
 * System V AMD64 calling convention:
 *   n -> %rdi        (long, n >= 1)
 *   a -> %xmm0       (double)
 *   x -> %rsi        (const double *)
 *   y -> %rdx        (double *, in/out)
 *
 * Uses AVX/AVX2 (4 doubles per iteration) plus a scalar tail.
 */

    .text
    .p2align 4
    .globl  axpy
    .type   axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm1          /* ymm1 = [a, a, a, a] */

    movq    %rdi, %rcx
    shrq    $2, %rcx                   /* rcx = n / 4 (full 256-bit blocks) */
    jz      .Ltail_setup

    .p2align 4
.Lmain_loop:
    vmovupd (%rsi), %ymm2              /* load x[i..i+3]        */
    vmulpd  %ymm1, %ymm2, %ymm2        /* a * x[i..i+3]         */
    vaddpd  (%rdx), %ymm2, %ymm2       /* + y[i..i+3]           */
    vmovupd %ymm2, (%rdx)              /* store back into y     */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lmain_loop

.Ltail_setup:
    andl    $3, %edi                   /* remaining elements: n & 3 */
    jz      .Ldone

    .p2align 4
.Ltail_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2        /* a * x[i] */
    vaddsd  (%rdx), %xmm2, %xmm2       /* + y[i]   */
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    vzeroupper                         /* avoid SSE/AVX transition penalty */
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
