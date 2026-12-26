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

.text
.globl sort8
.type sort8, @function
.align 16

sort8:
    /* Prologue: save callee-saved registers */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Parameters:
     * %rdi = n (number of elements, multiple of 8)
     * %rsi = a (pointer to array of long)
     */

    movq %rdi, %rbx       /* rbx = n */
    movq %rsi, %r12       /* r12 = a (base pointer) */
    xorq %r13, %r13       /* r13 = loop index i = 0 */

    /* Check if n == 0 */
    testq %rbx, %rbx
    jz .Ldone

.Lloop:
    /* Load 8 elements from a[i] into YMM register */
    vmovdqu (%r12,%r13,8), %ymm0

    /* ===== 8-element Batcher's odd-even mergesort network ===== */
    /* Indices in YMM (4 per 128-bit lane): 
     * Low lane:  [0, 1, 2, 3]
     * High lane: [4, 5, 6, 7]
     */

    /* Stage 1: Compare-swap (0,1), (2,3), (4,5), (6,7) */
    vpermq   $0x4e, %ymm0, %ymm1        /* swap adjacent: [1,0,3,2,5,4,7,6] */
    vminpd   %ymm1, %ymm0, %ymm2        /* min of each pair */
    vmaxpd   %ymm1, %ymm0, %ymm3        /* max of each pair */
    vblendpd $0x55, %ymm3, %ymm2, %ymm0 /* interleave: [min0,max0,min1,max1,min2,max2,min3,max3] */

    /* Stage 2: Compare-swap (0,2), (1,3), (4,6), (5,7) */
    vpermq   $0xb1, %ymm0, %ymm1        /* swap 0<->2, 1<->3 within each lane */
    vminpd   %ymm1, %ymm0, %ymm2
    vmaxpd   %ymm1, %ymm0, %ymm3
    vblendpd $0x33, %ymm3, %ymm2, %ymm0 /* interleave pairs */

    /* Stage 3: Compare-swap (1,2), (5,6) */
    vpermq   $0x4e, %ymm0, %ymm1        /* swap adjacent: [1,0,3,2,5,4,7,6] */
    vminpd   %ymm1, %ymm0, %ymm2
    vmaxpd   %ymm1, %ymm0, %ymm3
    vblendpd $0x55, %ymm3, %ymm2, %ymm0

    /* Stage 4: Compare-swap (0,4), (1,5), (2,6), (3,7) - cross lanes */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm1 /* swap low/high 128-bit lanes */
    vminpd       %ymm1, %ymm0, %ymm2
    vmaxpd       %ymm1, %ymm0, %ymm3
    vblendpd     $0x0f, %ymm3, %ymm2, %ymm0 /* take low from min, high from max */

    /* Stage 5: Compare-swap (2,4), (3,5) */
    vpermq       $0x4e, %ymm0, %ymm1        /* swap adjacent */
    vminpd       %ymm1, %ymm0, %ymm2
    vmaxpd       %ymm1, %ymm0, %ymm3
    vblendpd     $0x55, %ymm3, %ymm2, %ymm0

    /* Stage 6: Compare-swap (1,2), (3,4), (5,6) */
    vpermq       $0xb1, %ymm0, %ymm1        /* swap 1<->2 within each lane */
    vminpd       %ymm1, %ymm0, %ymm2
    vmaxpd       %ymm1, %ymm0, %ymm3
    vblendpd     $0x55, %ymm3, %ymm2, %ymm0

    /* Store sorted 8 elements back to a[i] */
    vmovdqu %ymm0, (%r12,%r13,8)

    /* Next group of 8 */
    addq $8, %r13
    cmpq %rbx, %r13
    jl .Lloop

.Ldone:
    /* Epilogue: restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size sort8, .-sort8
