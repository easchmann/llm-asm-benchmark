/*
 * scal(long n, double a, double *x)
 *
 *   System V AMD64 ABI:
 *     n  -> %rdi
 *     a  -> %xmm0
 *     x  -> %rsi
 *
 *   for (i = 0; i < n; ++i) x[i] = a * x[i];
 *
 *   Uses AVX/AVX2 (vmulpd / vmulsd / vbroadcastsd).  No AVX-512.
 *   No calls to any other function.
 */

        .text
        .globl  scal
        .type   scal, @function
        .align  16
scal:
        testq   %rdi, %rdi              /* nothing to do if n <= 0   */
        jle     .Ldone

        /* ymm8 = (a, a, a, a), scalar a stays in %xmm0 for the tail */
        vbroadcastsd %xmm0, %ymm8

        movq    %rdi, %rcx              /* rcx = n                    */
        shrq    $2, %rdi                /* rdi = number of 4-wide steps  */
        andq    $3, %rcx                /* rcx = scalar remainder (0..3) */

        testq   %rdi, %rdi
        je      .Ltail

        /* Vector loop: process 4 doubles (32 bytes) per iteration.   */
        .align  16
.Lvec:
        vmovupd (%rsi), %ymm1           /* unaligned load is safe      */
        vmulpd  %ymm8, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        decq    %rdi
        jnz     .Lvec

.Ltail:
        testq   %rcx, %rcx
        je      .Lend

        /* Scalar tail: at most 3 elements.                           */
.Lscalar:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lscalar

.Lend:
        vzeroupper                      /* avoid AVX->SSE transition penalty */
.Ldone:
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
