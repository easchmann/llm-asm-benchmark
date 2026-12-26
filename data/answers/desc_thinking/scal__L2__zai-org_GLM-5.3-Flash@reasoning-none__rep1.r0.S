/*
 * void scal(long n, double a, double *x)
 *
 * Computes x = a * x in place, where x is a vector of n doubles.
 *
 * System V AMD64 calling convention:
 *   rdi  = n      (long, first integer argument)
 *   xmm0 = a      (double, first floating-point argument)
 *   rsi  = x      (double *, second... third argument's pointer slot)
 *
 * Only baseline SSE2 instructions are used (guaranteed on every
 * x86-64 CPU). All vector loads/stores are unaligned (movupd/movsd),
 * so no assumptions are made about the alignment of x. The element
 * count n is a runtime value; the loop processes 8, then 4, then 2
 * doubles per iteration and finishes with a scalar tail.
 */

    .text
    .globl scal
    .type  scal, @function

scal:
    /* xmm0 = { a, a } : splat the scalar into both lanes. */
    unpcklpd %xmm0, %xmm0

    /*
     * Main loop: 8 doubles (64 bytes) per iteration.
     * rdi = number of elements left to process
     * rsi = pointer to the next unprocessed element
     */
.Lmain8:
    cmpq $8, %rdi
    jb   .Lmain4

    movupd  0(%rsi), %xmm1
    movupd 16(%rsi), %xmm2
    movupd 32(%rsi), %xmm3
    movupd 48(%rsi), %xmm4

    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    mulpd   %xmm0, %xmm4

    movupd  %xmm1,  0(%rsi)
    movupd  %xmm2, 16(%rsi)
    movupd  %xmm3, 32(%rsi)
    movupd  %xmm4, 48(%rsi)

    addq    $64, %rsi
    subq    $8,  %rdi
    jmp     .Lmain8

    /* Middle loop: 4 doubles (32 bytes) per iteration. */
.Lmain4:
    cmpq $4, %rdi
    jb   .Ltwo

    movupd  0(%rsi), %xmm1
    movupd 16(%rsi), %xmm2

    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2

    movupd  %xmm1,  0(%rsi)
    movupd  %xmm2, 16(%rsi)

    addq    $32, %rsi
    subq    $4,  %rdi
    jmp     .Lmain4

    /* Handle a remaining pair of doubles. */
.Ltwo:
    cmpq $2, %rdi
    jb   .Lone

    movupd (%rsi), %xmm1
    mulpd  %xmm0,  %xmm1
    movupd %xmm1,  (%rsi)

    addq   $16, %rsi
    subq   $2,  %rdi

    /* Handle the final single double (n >= 1, so at most one left). */
.Lone:
    testq %rdi, %rdi
    je    .Ldone

    movsd (%rsi), %xmm1
    mulsd %xmm0,  %xmm1
    movsd %xmm1,  (%rsi)

.Ldone:
    ret

    .size scal, .-scal
