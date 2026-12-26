/* popcount.S - Population count for array of 64-bit integers */
#include <linux/version.h>

/* void popcount(long n, const unsigned long *a, long *counts) */
/* System V AMD64 ABI: n=RDI, a=RSI, counts=RDX */

.section .text
.align 16
.globl popcount
.type popcount, @function
popcount:
    /* Check if n <= 0 (though spec says n >= 1) */
    testq   %rdi, %rdi
    jle     .Lreturn

    /* Main loop: process one element per iteration using hardware POPCNT */
    .align 16
.Lloop:
    /* POPCNT supports memory source operand: popcnt src, dest */
    /* Load 64-bit value from a[i], compute popcount into RAX */
    popcnt  (%rsi), %rax

    /* Store result to counts[i] */
    movq    %rax, (%rdx)

    /* Advance pointers by 8 bytes (sizeof(unsigned long)) */
    addq    $8, %rsi
    addq    $8, %rdx

    /* Decrement counter and loop */
    decq    %rdi
    jne     .Lloop

.Lreturn:
    retq

.size popcount, .-popcount
