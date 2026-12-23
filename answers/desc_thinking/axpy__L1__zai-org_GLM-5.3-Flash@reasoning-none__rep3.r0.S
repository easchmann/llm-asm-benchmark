/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * Computes: y[i] = a * x[i] + y[i], for i = 0 .. n-1 (double precision).
 *
 * System V AMD64 (Linux) argument passing:
 *   rdi  = n
 *   xmm0 = a
 *   rsi  = x
 *   rdx  = y
 *
 * Strategy:
 *   - Broadcast `a` into a YMM register and run the bulk of the data through
 *     a 4-element (256-bit) AVX loop using unaligned loads/stores, so no
 *     alignment assumptions are made about x/y.
 *   - Process the remaining n % 4 elements with VEX-encoded scalar
 *     instructions (no IEEE/FMA reassociation: mul then add, matching the
 *     exact rounding of a*x[i] + y[i]).
 *   - vzeroupper before returning to avoid AVX/SSE state-transition stalls
 *     in the caller.
 *
 * No calls, no callee-saved registers touched, no AVX-512.
 */

    .text
    .globl axpy
    .type  axpy, @function

axpy:
    /* Split n: rcx = n / 4 full vector blocks, r8 = n % 4 remainder */
    movq    %rdi, %rcx
    movq    %rcx, %r8
    andq    $3, %r8                  /* r8  = n % 4 (scalar tail count) */
    shrq    $2, %rcx                 /* rcx = n / 4 (vector block count) */

    /* ymm1 = { a, a, a, a } ; xmm0 low lane still holds a for the tail */
    vbroadcastsd %xmm0, %ymm1

    testq   %rcx, %rcx
    je      .Ltail

    .p2align 4
.Lvec:
    vmovupd (%rsi), %ymm2            /* ymm2 = x[i .. i+3]        */
    vmulpd  %ymm1, %ymm2, %ymm2      /* ymm2 = a * x[i .. i+3]    */
    vaddpd  (%rdx), %ymm2, %ymm2     /* ymm2 += y[i .. i+3]       */
    vmovupd %ymm2, (%rdx)            /* y[i .. i+3] = result      */
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $1, %rcx
    jne     .Lvec

.Ltail:
    testq   %r8, %r8
    je      .Ldone

.Ltail_loop:
    vmovsd  (%rsi), %xmm2            /* xmm2 = x[i]               */
    vmulsd  %xmm0, %xmm2, %xmm2      /* xmm2 = a * x[i]           */
    vaddsd  (%rdx), %xmm2, %xmm2     /* xmm2 += y[i]              */
    vmovsd  %xmm2, (%rdx)            /* y[i] = result             */
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %r8
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy

    /* Mark stack as non-executable */
    .section .note.GNU-stack,"",@progbits
