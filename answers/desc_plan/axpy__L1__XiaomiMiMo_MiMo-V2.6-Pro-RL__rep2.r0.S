/*
 * axpy: y[i] <- a * x[i] + y[i]   for i = 0 .. n-1
 *
 * System V AMD64 ABI:
 *   rdi = n (long, >= 1)
 *   xmm0 = a (double)
 *   rsi = x (const double *)
 *   rdx = y (double *, in/out)
 *
 * Strategy: 4 elements/iteration with 256-bit AVX2 vectors, then one
 * 2-element SSE2-width step, then one scalar step.  Unaligned moves are
 * used throughout, no access ever crosses index n-1, and no FMA is used
 * so the rounding behaviour matches the C expression exactly.
 */

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        vbroadcastsd %xmm0, %ymm0          /* ymm0 = [a, a, a, a]            */

        movq    %rdi, %rcx
        shrq    $2, %rcx                   /* rcx = n / 4  (full vector iters)*/
        andl    $3, %edi                   /* edi = n & 3 (tail element count)*/

        testq   %rcx, %rcx
        jz      .Ltail                     /* n < 4: skip the vector loop     */

        .p2align 4
.Lloop:
        vmovupd (%rsi), %ymm1              /* ymm1 = x[i..i+3]               */
        vmovupd (%rdx), %ymm2              /* ymm2 = y[i..i+3]               */
        vmulpd  %ymm0, %ymm1, %ymm3        /* ymm3 = a * x[i..i+3]           */
        vaddpd  %ymm3, %ymm2, %ymm2        /* ymm2 = a*x[i..i+3] + y[i..i+3] */
        vmovupd %ymm2, (%rdx)              /* store                          */
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lloop

.Ltail:
        testl   $2, %edi                   /* two elements left?             */
        jz      .Lsingle

        vmovupd (%rsi), %xmm1
        vmovupd (%rdx), %xmm2
        vmulpd  %xmm0, %xmm1, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vmovupd %xmm2, (%rdx)
        addq    $16, %rsi
        addq    $16, %rdx

.Lsingle:
        testl   $1, %edi                   /* one element left?              */
        jz      .Ldone

        vmovsd  (%rsi), %xmm1
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
