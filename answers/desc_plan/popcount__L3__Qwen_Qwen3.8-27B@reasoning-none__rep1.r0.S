/*
 * popcount: compute population count of each 64-bit element in array a,
 * storing results in counts.
 *
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * System V x86-64 calling convention:
 *   %rdi = n
 *   %rsi = a
 *   %rdx = counts
 *
 * Uses POPCNT instruction for each element.
 */

    .text
    .globl popcount
    .type popcount, @function

popcount:
    /* %rdi = n, %rsi = a, %rdx = counts */
    /* Use %rax for the value, %rcx as loop counter/index */

    /* We'll use pointer arithmetic to avoid repeated multiplications.
       Advance a and counts pointers, count down n. */

.Lloop:
    testq %rdi, %rdi
    jle .Ldone

    /* Load 64-bit value from a (%rsi) */
    movq  (%rsi), %rax

    /* Count set bits */
    popcntq %rax, %rax

    /* Store result to counts (%rdx) */
    movq  %rax, (%rdx)

    /* Advance pointers by 8 bytes each */
    addq  $8, %rsi
    addq  $8, %rdx

    /* Decrement counter */
    decq  %rdi

    jmp   .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
