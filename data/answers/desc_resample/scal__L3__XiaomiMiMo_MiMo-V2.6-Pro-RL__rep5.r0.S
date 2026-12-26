/*
 * scal(long n, double a, double *x)
 *
 * System V AMD64 ABI:
 *   RDI   = n  (number of doubles, n >= 1)
 *   XMM0  = a  (scale factor)
 *   RSI   = x  (pointer to n doubles, updated in place)
 *
 * Uses AVX (256-bit packed doubles) for the bulk of the work and
 * scalar SSE2 operations for the remaining 1..3 elements, so we never
 * read or write past the end of the array.
 */

        .text
        .globl  scal
        .type   scal, @function
        .align  16
scal:
        vbroadcastsd %xmm0, %ymm1        /* ymm1 = [a, a, a, a]           */

        cmpq    $4, %rdi                 /* fewer than 4 elements?        */
        jb      .Lscalar

        .align  16
.Lvec:                                 /* main loop: 4 doubles per pass */
        vmovupd (%rsi), %ymm2            /* unaligned load of 4 doubles   */
        vmulpd  %ymm1, %ymm2, %ymm2      /* x[i..i+3] *= a                */
        vmovupd %ymm2, (%rsi)            /* unaligned store               */
        addq    $32, %rsi
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec

.Lscalar:                              /* handle the tail: 0..3 left    */
        testq   %rdi, %rdi
        jle     .Ldone

.Lloop:                                /* scalar copy of the remainder  */
        movsd   (%rsi), %xmm2
        mulsd   %xmm0, %xmm2             /* xmm0 still holds a            */
        movsd   %xmm2, (%rsi)
        addq    $8, %rsi
        decq    %rdi
        jne     .Lloop

.Ldone:
        vzeroupper                       /* avoid AVX/SSE transition cost */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
