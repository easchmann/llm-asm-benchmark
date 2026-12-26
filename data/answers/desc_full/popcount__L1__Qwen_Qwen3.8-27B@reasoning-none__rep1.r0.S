/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * For each i from 0 to n-1:
 *     counts[i] = number of 1-bits in a[i]
 *
 * Uses BMI2 popcnt instruction for efficient population count.
 */

    .text
    .globl popcount
    .type popcount, @function

popcount:
    /*
     * System V x86-64 calling convention:
     *   %rdi = n
     *   %rsi = a
     *   %rdx = counts
     */
    test $0, %rdi
    jz .Ldone

    movq %rsi, %rcx      /* rcx = a pointer */
    movq %rdx, %r8       /* r8 = counts pointer */
    movq %rdi, %r9       /* r9 = i counter */

.Lloop:
    movq (%rcx, %r9, 8), %rax   /* load a[i] */
    popcnt %rax, %rax           /* popcount of a[i] */
    movq %rax, (%r8, %r9, 8)    /* store to counts[i] */
    incq %r9
    cmpq %rdi, %r9
    jl .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
