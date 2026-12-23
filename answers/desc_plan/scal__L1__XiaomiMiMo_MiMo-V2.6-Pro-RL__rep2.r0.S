/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64: n in %rdi, a in %xmm0, x in %rsi.
 * Computes x[i] = a * x[i] for i = 0 .. n-1 (n >= 1).
 *
 * Uses AVX/AVX2 (256-bit vector work) and SSE/AVX scalar doubles for the
 * remainder 0..3 elements.  No calls, no stack use, no callee-saved regs.
 */

        .text
        .globl  scal
        .type   scal, @function
scal:
        movq    %rdi, %rdx          /* rdx = n                       */
        andq    $3, %rdx            /* rdx = T = n & 3   (tail count) */
        shrq    $2, %rdi            /* rdi = V = n >> 2  (vector count) */

        /* ymm1 = (a, a, a, a): reads only the low 64 bits of xmm0 */
        vbroadcastsd %xmm0, %ymm1

        testq   %rdi, %rdi
        jz      .Ltail

        .p2align 4
.Lvec:
        vmovupd (%rsi), %ymm2       /* unaligned load:  x[4k .. 4k+3]  */
        vmulpd  %ymm1, %ymm2, %ymm2 /* ymm2 *= (a,a,a,a)              */
        vmovupd %ymm2, (%rsi)       /* store back in place            */
        addq    $32, %rsi           /* next 4 doubles = 32 bytes      */
        decq    %rdi
        jnz     .Lvec

.Ltail:
        testq   %rdx, %rdx
        jz      .Ldone

        .p2align 4
.Lscalar:
        vmovsd  (%rsi), %xmm2       /* load one double                */
        vmulsd  %xmm1, %xmm2, %xmm2 /* xmm2 *= a                      */
        vmovsd  %xmm2, (%rsi)       /* store back in place            */
        addq    $8, %rsi
        decq    %rdx
        jnz     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
