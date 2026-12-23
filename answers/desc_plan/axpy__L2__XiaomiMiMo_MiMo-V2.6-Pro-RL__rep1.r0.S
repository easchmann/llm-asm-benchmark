/*
 * axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 ABI:  n in %rdi, a in %xmm0, x in %rsi, y in %rdx.
 * Computes y[i] = (a * x[i]) + y[i] for i in [0, n), in double precision.
 *
 * Uses AVX2 256-bit packed doubles for blocks of 4 elements and
 * VEX-encoded scalar doubles for the 0..3 leftover elements.
 * No AVX-512, no FMA (so the arithmetic is exactly a*x + y).
 */

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    /* Nothing to do for n <= 0 (n >= 1 is guaranteed, this is only hygiene). */
    test    %rdi, %rdi
    jle     .Ldone

    /* ymm3 = [a, a, a, a]; xmm0 keeps the scalar a untouched. */
    vbroadcastsd %xmm0, %ymm3

    /* k = floor(n/4)  in %rax ;  t = n % 4  in %rdi */
    mov     %rdi, %rax
    shr     $2, %rax
    and     $3, %rdi

    test    %rax, %rax
    je      .Ltail

    .p2align 4
.Lvector:
    vmovupd (%rsi), %ymm1           /* x[i..i+3]                */
    vmovupd (%rdx), %ymm2           /* y[i..i+3]                */
    vmulpd  %ymm3, %ymm1, %ymm1     /* ymm1 = a * x[i..i+3]     */
    vaddpd  %ymm2, %ymm1, %ymm1     /* ymm1 += y[i..i+3]        */
    vmovupd %ymm1, (%rdx)           /* store y[i..i+3]          */
    add     $32, %rsi               /* next 4 doubles of x      */
    add     $32, %rdx               /* next 4 doubles of y      */
    dec     %rax
    jnz     .Lvector

.Ltail:
    test    %rdi, %rdi
    je      .Ldone

    .p2align 4
.Lscalar:
    vmulsd  (%rsi), %xmm0, %xmm1    /* xmm1 = a * x[i]          */
    vaddsd  (%rdx), %xmm1, %xmm1    /* xmm1 += y[i]             */
    vmovsd  %xmm1, (%rdx)           /* store y[i]               */
    add     $8, %rsi                /* next double of x         */
    add     $8, %rdx                /* next double of y         */
    dec     %rdi
    jnz     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
