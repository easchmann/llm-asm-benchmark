/* void scal(long n, double a, double *x)
 * x[i] <- a * x[i] for i in [0, n)
 *
 * System V AMD64 ABI:
 *   rdi = n        (>= 1)
 *   xmm0 = a
 *   rsi = x
 *
 * Uses AVX (256-bit) with a 4-double vector loop, peels elements until
 * the pointer is 32-byte aligned, and handles the remainder scalar with
 * mulsd.
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    /* Broadcast the scalar multiplier into all lanes of %ymm1. */
    vbroadcastsd    %xmm0, %ymm1

    movq    %rdi, %r8           /* %r8 = number of elements remaining */
    xorl    %r9d, %r9d          /* %r9 = element index i */

    /* ------------------------------------------------------------
     * Peel loop: process one element at a time until %rsi is
     * 32-byte aligned (at most a few iterations).
     * ------------------------------------------------------------ */
.Lpeel:
    testq   %r8, %r8
    je      .Ldone              /* no elements left at all */
    leaq    (%rsi,%r9,8), %rax
    testb   $31, %al
    je      .Lvecprep           /* pointer now 32-byte aligned */

    vmovsd  (%rsi,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r9,8)
    incq    %r9
    decq    %r8
    jmp     .Lpeel

    /* ------------------------------------------------------------
     * Vector loop: process 4 doubles per iteration while aligned.
     * ------------------------------------------------------------ */
.Lvecprep:
    movq    %r8, %rcx           /* %rcx = elements remaining */
    andl    $3, %r8d            /* %r8 = scalar tail count (n % 4) */
    subq    %r8, %rcx           /* %rcx = vectorized count */
    testq   %rcx, %rcx
    je      .Ltail

.Lvecloop:
    vmovupd (%rsi,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%r9,8)
    addq    $4, %r9
    subq    $4, %rcx
    jne     .Lvecloop

    /* ------------------------------------------------------------
     * Scalar tail: handle the last (n % 4) elements.
     * ------------------------------------------------------------ */
.Ltail:
    testq   %r8, %r8
    je      .Ldone
.Ltailloop:
    vmovsd  (%rsi,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r9,8)
    incq    %r9
    decq    %r8
    jne     .Ltailloop

.Ldone:
    vzeroupper
    ret

    .size   scal, . - scal
    .section .note.GNU-stack,"",@progbits
