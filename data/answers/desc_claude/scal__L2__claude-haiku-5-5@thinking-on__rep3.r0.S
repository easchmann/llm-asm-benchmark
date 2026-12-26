/*
 * void scal(long n, double a, double *x)
 *   x[i] = a * x[i] for i in [0, n)
 *
 * Arguments (System V AMD64):
 *   %rdi = n
 *   %xmm0 = a
 *   %rsi = x
 */

    .text
    .globl  scal
    .type   scal, @function

scal:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Broadcast a into all four lanes of %ymm1 (AVX2 vbroadcastsd from register). */
    vbroadcastsd %xmm0, %ymm1

    movq    %rdi, %rcx
    shrq    $3, %rcx            /* rcx = n / 8 full blocks */
    jz      .Lrem

.Lloop8:
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm2, (%rsi)
    vmovupd %ymm3, 32(%rsi)
    addq    $64, %rsi
    decq    %rcx
    jnz     .Lloop8

.Lrem:
    movq    %rdi, %rcx
    andq    $7, %rcx            /* rcx = n % 8 remaining elements */
    jz      .Ldone_v

.Ltail:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ltail

.Ldone_v:
    vzeroupper
    ret

.Ldone:
    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
