/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 *   for (long i = 0; i < n; i++)
 *       y[i] = a * x[i] + y[i];
 *
 * System V AMD64 argument registers:
 *   n -> %rdi,  a -> %xmm0,  x -> %rsi,  y -> %rdx
 *
 * Vector plan (AVX/AVX2, no FMA, no AVX-512, no calls):
 *   - main loop:   8 doubles per iteration (two 4-lane YMM blocks)
 *   - second loop: 4 doubles per iteration (one YMM block)
 *   - scalar tail: remaining 0..3 doubles
 */
    .text
    .globl  axpy
    .type   axpy, @function
    .p2align 4
axpy:
    /* Guard n == 0 (n >= 1 is guaranteed, but stay safe) */
    test    %rdi, %rdi
    jz      .Ldone

    /* ymm1 = { a, a, a, a } */
    vbroadcastsd %xmm0, %ymm1

    /* ---------- main loop: 8 doubles per iteration ---------- */
    .p2align 4
.Lloop8:
    cmp     $8, %rdi
    jb      .Lloop4

    vmovupd    0(%rsi), %ymm0          /* x[i..i+3]      */
    vmovupd   32(%rsi), %ymm2          /* x[i+4..i+7]    */
    vmulpd   %ymm1, %ymm0, %ymm0       /* a * x[i..i+3]  */
    vmulpd   %ymm1, %ymm2, %ymm2       /* a * x[i+4..i+7]*/
    vaddpd     0(%rdx), %ymm0, %ymm0   /* + y[i..i+3]    */
    vaddpd    32(%rdx), %ymm2, %ymm2   /* + y[i+4..i+7]  */
    vmovupd  %ymm0,    0(%rdx)         /* y[i..i+3]      */
    vmovupd  %ymm2,   32(%rdx)         /* y[i+4..i+7]    */

    add     $64, %rsi
    add     $64, %rdx
    sub     $8, %rdi
    jmp     .Lloop8

    /* ---------- middle loop: 4 doubles per iteration ---------- */
    .p2align 4
.Lloop4:
    cmp     $4, %rdi
    jb      .Ltail

    vmovupd (%rsi), %ymm0              /* x[i..i+3]     */
    vmulpd  %ymm1, %ymm0, %ymm0        /* a * x[i..i+3] */
    vaddpd  (%rdx), %ymm0, %ymm0       /* + y[i..i+3]   */
    vmovupd %ymm0, (%rdx)              /* y[i..i+3]     */

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    jmp     .Lloop4

    /* ---------- scalar tail: 1 double per iteration ---------- */
    /* xmm1 (low lane of the broadcast vector) still holds a */
    .p2align 4
.Ltail:
    test    %rdi, %rdi
    jz      .Ldone
.Ltail_loop:
    vmulsd  (%rsi), %xmm1, %xmm0       /* a * x[i]  */
    vaddsd  (%rdx), %xmm0, %xmm0       /* + y[i]    */
    vmovsd  %xmm0, (%rdx)              /* y[i]      */

    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
