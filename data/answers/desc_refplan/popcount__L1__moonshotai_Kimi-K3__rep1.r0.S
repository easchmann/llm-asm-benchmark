/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 calling convention:
 *   rdi = n (number of elements, >= 1)
 *   rsi = a (input array of unsigned long)
 *   rdx = counts (output array of long)
 *
 * For each i: counts[i] = number of 1 bits in a[i].
 *
 * Implementation: SWAR shift-and-mask bit counting in general-purpose
 * registers (POPCNT is not part of SSE2/AVX/AVX2).
 *
 *   v = v - ((v >> 1) & 0x5555555555555555)          // 2-bit sums
 *   v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
 *                                                      // 4-bit sums
 *   v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F            // 8-bit sums
 *   v = (v * 0x0101010101010101) >> 56                 // top byte = total
 *
 * Register usage (all caller-saved, nothing saved/restored):
 *   rdi = remaining elements (counts down to 0)
 *   rsi = input pointer  (advances 8 bytes per element)
 *   rdx = output pointer (advances 8 bytes per element)
 *   rax = current value being counted
 *   rcx = temporary
 *   r8  = 0x5555555555555555
 *   r9  = 0x3333333333333333
 *   r10 = 0x0F0F0F0F0F0F0F0F
 *   r11 = 0x0101010101010101
 */

    .text
    .p2align 4
    .globl  popcount
    .type   popcount, @function
popcount:
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11

    /* n >= 1, so a do-while loop is sufficient */
.Lloop:
    movq    (%rsi), %rax        /* v = a[i] */

    /* v = v - ((v >> 1) & 0x5555...) */
    movq    %rax, %rcx
    shrq    $1, %rcx            /* logical shift: count all 64 bits   */
    andq    %r8, %rcx
    subq    %rcx, %rax

    /* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) */
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rax
    andq    %r9, %rcx
    addq    %rcx, %rax

    /* v = (v + (v >> 4)) & 0x0F0F... */
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax          /* each byte now holds 0..8 */

    /* v = (v * 0x0101...) >> 56 ; top byte accumulates the sum */
    imulq   %r11, %rax          /* low 64 bits of product */
    shrq    $56, %rax           /* total popcount, 0..64 */

    movq    %rax, (%rdx)        /* counts[i] = v */

    addq    $8, %rsi            /* advance input pointer  */
    addq    $8, %rdx            /* advance output pointer */
    subq    $1, %rdi
    jne     .Lloop

    ret
    .size   popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
