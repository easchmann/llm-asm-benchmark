/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 *   for (i = 0; i < n; i++) y[i] = a * x[i] + y[i];
 *
 * System V AMD64 ABI:
 *   %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
 *
 * Strategy:
 *   - first the n & 3 leading elements are done with scalar SSE (1 loop trip),
 *   - then the remaining (multiple of 4) elements in 4-wide AVX chunks,
 *     using unaligned loads/stores so any double-typed pointer works.
 *   Only SSE2/AVX instructions are used (no FMA, no AVX-512).
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        movq    %rdi, %rax
        andq    $3, %rax              /* tail count = n & 3        */
        subq    %rax, %rdi            /* n aligned down to /4      */
        shrq    $2, %rdi              /* number of 4-element groups*/

        vbroadcastsd %xmm0, %ymm0     /* ymm0 = [a, a, a, a]       */

        testq   %rax, %rax
        jz      .Lvec

        /* ---- scalar prologue: 1..3 elements ---- */
        .p2align 4
.Ltail:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1   /* a * x[i]                  */
        vaddsd  (%rdx), %xmm1, %xmm1  /* + y[i]                    */
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jnz     .Ltail

.Lvec:
        testq   %rdi, %rdi
        jz      .Lret

        /* ---- main loop: 4 doubles per iteration ---- */
        .p2align 4
.Lloop:
        vmovupd (%rsi), %ymm1
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1   /* a * x[i..i+3]             */
        vaddpd  %ymm2, %ymm1, %ymm1   /* + y[i..i+3]               */
        vmovupd %ymm1, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rdi
        jnz     .Lloop

.Lret:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
