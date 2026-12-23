/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   rdi  = n      (long)
 *   xmm0 = a      (double)
 *   rsi  = x      (const double *)
 *   rdx  = y      (double *, in/out)
 *
 * Computes y[i] += a * x[i] for i in [0, n).
 *
 * Uses AVX/AVX2 (vbroadcastsd reg form is AVX2), no AVX-512, no FMA,
 * so the result matches the plain mul+add rounding of the C code.
 * All vector accesses are unaligned-safe (vmovupd / VEX mem operands),
 * so x and y need not be 32-byte aligned.
 */

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    /* broadcast a into all four lanes of ymm0 (AVX2) */
    vbroadcastsd    %xmm0, %ymm0

    /* -------- main loop: 8 doubles per iteration -------- */
    movq    %rdi, %rcx
    shrq    $3, %rcx              /* rcx = n / 8 */
    jz      .Ltry4

    .p2align 4
.Lloop8:
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1   /* a * x[i..i+3]   */
    vmulpd  %ymm0, %ymm2, %ymm2   /* a * x[i+4..i+7] */
    vaddpd  (%rdx), %ymm1, %ymm1  /* + y[i..i+3]     */
    vaddpd  32(%rdx), %ymm2, %ymm2
    vmovupd %ymm1, (%rdx)
    vmovupd %ymm2, 32(%rdx)
    addq    $64, %rsi
    addq    $64, %rdx
    decq    %rcx
    jnz     .Lloop8

    /* -------- one 4-double block if (n & 4) -------- */
.Ltry4:
    testq   $4, %rdi
    jz      .Ltail_count
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx

    /* -------- scalar remainder: n & 3 elements -------- */
.Ltail_count:
    andq    $3, %rdi
    jz      .Ldone
.Ltail:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
