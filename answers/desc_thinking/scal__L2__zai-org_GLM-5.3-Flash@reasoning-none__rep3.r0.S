/*
 * void scal(long n, double a, double *x)
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place (BLAS dscal-style).
 *
 * System V AMD64 calling convention:
 *   %rdi  = n        (long, n >= 1)
 *   %xmm0 = a        (double scalar)
 *   %rsi  = x        (pointer to n doubles)
 *
 * Uses AVX for the main loop, scalar (VEX) ops for the remainder so we
 * never read or write past the end of x.
 */

    .text
    .p2align 4
    .globl  scal
    .type   scal, @function
scal:
    /* Broadcast the scalar a into every lane of %ymm1.
       The low 128 bits (%xmm1) keep {a, a} for the scalar tail. */
    vbroadcastsd    %xmm0, %ymm1        /* %ymm1 = {a,a,a,a,a,a,a,a} */

    movq            %rdi, %rax          /* %rax = n */
    cmpq            $8, %rax
    jb              .Ltail              /* n < 8 -> straight to tail */

    /*
     * Main loop: 8 doubles (two 256-bit vectors) per iteration.
     * Two independent multiply/load chains for some ILP.
     */
.Lloop:
    vmulpd          (%rsi), %ymm1, %ymm0    /* x[0..3] * a      */
    vmulpd          32(%rsi), %ymm1, %ymm2  /* x[4..7] * a      */
    vmovupd         %ymm0, (%rsi)
    vmovupd         %ymm2, 32(%rsi)
    addq            $64, %rsi
    subq            $8, %rax
    cmpq            $8, %rax
    jae             .Lloop

.Ltail:
    /* Handle the remaining 0..7 elements one at a time.
       %xmm1 = {a, a} still holds the broadcast scalar. */
    testq           %rax, %rax
    je              .Ldone
.Ltail_loop:
    vmovsd          (%rsi), %xmm0
    vmulsd          %xmm1, %xmm0, %xmm0
    vmovsd          %xmm0, (%rsi)
    addq            $8, %rsi
    subq            $1, %rax
    jne             .Ltail_loop

.Ldone:
    vzeroupper                          /* clear upper YMM state */
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
