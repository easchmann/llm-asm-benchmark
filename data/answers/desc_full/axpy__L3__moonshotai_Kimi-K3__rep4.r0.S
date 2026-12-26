/* void axpy(long n, double a, const double *x, double *y)
 *
 *   rdi = n          (n >= 1)
 *   xmm0 = a
 *   rsi = x          (const double *)
 *   rdx = y          (double *, in/out)
 *
 * Computes y[i] += a * x[i] for i = 0 .. n-1.
 * Uses AVX (256-bit, 4 doubles per iteration) plus a scalar tail.
 */
    .text
    .globl  axpy
    .p2align 4
axpy:
    vbroadcastsd %xmm0, %ymm1        /* ymm1 = { a, a, a, a } */

    movq    %rdi, %rcx
    shrq    $2, %rcx                 /* rcx = n / 4 (vector iterations) */
    jz      .Ltail

    .p2align 4
.Lloop4:
    vmovupd (%rsi), %ymm2            /* ymm2 = x[i..i+3]            */
    vmulpd  %ymm1, %ymm2, %ymm2      /* ymm2 = a * x[i..i+3]        */
    vaddpd  (%rdx), %ymm2, %ymm2     /* ymm2 += y[i..i+3]           */
    vmovupd %ymm2, (%rdx)            /* y[i..i+3] = ymm2            */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lloop4

.Ltail:
    movl    %edi, %ecx
    andl    $3, %ecx                 /* rcx = n % 4 (remaining elements) */
    jz      .Ldone

.Lloop1:
    vmovsd  (%rsi), %xmm2            /* scalar: y[i] += a * x[i] */
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rdx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decl    %ecx
    jnz     .Lloop1

.Ldone:
    vzeroupper                       /* avoid AVX/SSE transition penalty */
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
