/*
 * axpy.S — y[i] = a * x[i] + y[i]  for i = 0 .. n-1  (double precision)
 *
 * System V AMD64 / Linux calling convention:
 *     %rdi  = n      (long, n >= 1)
 *     %xmm0 = a      (double)
 *     %rsi  = x      (const double *, n elements)
 *     %rdx  = y      (double *, n elements, in-place; does not overlap x)
 *
 * Main loop: AVX 256-bit, 4 doubles per iteration.
 * Remainder (n % 4): scalar 128-bit arithmetic.
 * Uses plain mul + add (no FMA) so results match the exact
 * two-operation semantics of the C statement.
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        testq   %rdi, %rdi              /* nothing to do for n <= 0            */
        jle     .Laxpy_done             /* (spec guarantees n >= 1)            */

        vbroadcastsd %xmm0, %ymm0       /* fill all 4 lanes of %ymm0 with a    */

        .p2align 4
.Laxpy_loop:                            /* process 4 doubles per iteration     */
        cmpq    $4, %rdi
        jb      .Laxpy_tail

        vmovupd (%rsi), %ymm1           /* x[i .. i+3]                         */
        vmulpd  %ymm0, %ymm1, %ymm1     /* a * x[i .. i+3]                     */
        vmovupd (%rdx), %ymm2           /* y[i .. i+3]                         */
        vaddpd  %ymm1, %ymm2, %ymm2     /* a * x[i .. i+3] + y[i .. i+3]       */
        vmovupd %ymm2, (%rdx)           /* store result to y[i .. i+3]         */

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        jmp     .Laxpy_loop

        .p2align 4
.Laxpy_tail:                            /* handle remaining 1 .. 3 elements    */
        testq   %rdi, %rdi
        je      .Laxpy_done
.Laxpy_scalar:
        vmovsd  (%rsi), %xmm1           /* x[i]                                */
        vmulsd  %xmm0, %xmm1, %xmm1     /* a * x[i]                            */
        vmovsd  (%rdx), %xmm2           /* y[i]                                */
        vaddsd  %xmm1, %xmm2, %xmm2     /* a * x[i] + y[i]                     */
        vmovsd  %xmm2, (%rdx)           /* y[i] = result                       */

        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rdi
        jne     .Laxpy_scalar

.Laxpy_done:
        vzeroupper                      /* leave YMM state clean before ret    */
        ret

        .size   axpy, .-axpy
        .section .note.GNU-stack,"",@progbits
