/*
 * sort8: Sort each consecutive group of 8 elements of array a into ascending order.
 *
 * void sort8(long n, long *a);
 *
 * Requirements:
 * - n is a positive multiple of 8
 * - a has n elements of type long (64-bit signed)
 * - Sorts in place using sorting network for 8 elements
 * - Uses AVX2 instructions for vectorized sorting
 * - No external function calls
 */

#include <immintrin.h>

.text
.globl sort8
.type sort8, @function
.align 16

sort8:
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13

    /* Parameters:
     * %rdi = n (number of elements, multiple of 8)
     * %rsi = a (pointer to array of long)
     */

    movq %rdi, %rbx       /* rbx = n */
    movq %rsi, %r12       /* r12 = a (base pointer) */
    xorl %r13d, %r13d     /* r13 = loop index i = 0 */

    /* Check if n == 0 */
    testq %rbx, %rbx
    jz .Ldone

.Lloop:
    /* Load 8 elements from a[i] into YMM register */
    vmovdqu (%r12,%r13,8), %ymm0

    /* Sorting network for 8 elements using AVX2 */
    /* Stage 1: Compare-swap (0,1), (2,3), (4,5), (6,7) */
    vpermq $0x4e, %ymm0, %ymm1        /* swap adjacent 64-bit elements: [1,0,3,2,5,4,7,6] */
    vminpd %ymm1, %ymm0, %ymm2        /* min of each pair */
    vmaxpd %ymm1, %ymm0, %ymm3        /* max of each pair */
    vblendpd $0x55, %ymm3, %ymm2, %ymm0  /* interleave: [min0,max0,min1,max1,min2,max2,min3,max3] */

    /* Stage 2: Compare-swap (0,2), (1,3), (4,6), (5,7) */
    vperm2i128 $0x11, %ymm0, %ymm0, %ymm1  /* swap 128-bit lanes within each 256-bit */
    vminpd %ymm1, %ymm0, %ymm2
    vmaxpd %ymm1, %ymm0, %ymm3
    vblendpd $0x33, %ymm3, %ymm2, %ymm0  /* interleave pairs */

    /* Stage 3: Compare-swap (1,2), (5,6) - cross-lane swaps */
    /* For elements 1&2, 5&6 we need cross-lane operations */
    vpermq $0xb1, %ymm0, %ymm1        /* swap elements 1<->2 and 5<->6 within each lane */
    vminpd %ymm1, %ymm0, %ymm2
    vmaxpd %ymm1, %ymm0, %ymm3
    vblendpd $0x55, %ymm3, %ymm2, %ymm0

    /* Stage 4: Compare-swap (0,4), (1,5), (2,6), (3,7) - cross 128-bit lanes */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm1  /* swap low and high 128-bit lanes */
    vminpd %ymm1, %ymm0, %ymm2
    vmaxpd %ymm1, %ymm0, %ymm3
    vblendpd $0x0f, %ymm3, %ymm2, %ymm0

    /* Stage 5: Compare-swap (2,4), (3,5) */
    vpermq $0x4e, %ymm0, %ymm1        /* swap adjacent within each 128-bit lane */
    vminpd %ymm1, %ymm0, %ymm2
    vmaxpd %ymm1, %ymm0, %ymm3
    vblendpd $0x55, %ymm3, %ymm2, %ymm0

    /* Stage 6: Compare-swap (1,2), (3,4), (5,6) */
    vpermq $0xb1, %ymm0, %ymm1
    vminpd %ymm1, %ymm0, %ymm2
    vmaxpd %ymm1, %ymm0, %ymm3
    vblendpd $0x55, %ymm3, %ymm2, %ymm0

    /* Store sorted 8 elements back to a[i] */
    vmovdqu %ymm0, (%r12,%r13,8)

    /* Next group of 8 */
    addq $8, %r13
    cmpq %rbx, %r13
    jl .Lloop

.Ldone:
    /* Epilogue */
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size sort8, .-sort8
