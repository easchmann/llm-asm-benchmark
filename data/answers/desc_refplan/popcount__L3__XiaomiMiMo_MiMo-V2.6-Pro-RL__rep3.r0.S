/* popcount(long n, const unsigned long *a, long *counts)
 *
 * For every element of a, store the number of set bits (0..64) into the
 * corresponding position of counts.  System V AMD64 ABI:
 *   rdi = n, rsi = a, rdx = counts
 *
 * Implemented with the classic SWAR "parallel bit count" in general purpose
 * registers (POPCNT is not part of SSE2/AVX/AVX2, so it is avoided).
 */

        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        /* Load the masks once:
         *   r8  = 0x5555555555555555  bits in pairs
         *   r9  = 0x3333333333333333  nibbles
         *   r10 = 0x0F0F0F0F0F0F0F0F  bytes
         *   r11 = 0x0101010101010101  multiplier for the horizontal sum
         */
        movabsq $0x5555555555555555, %r8
        movabsq $0x3333333333333333, %r9
        movabsq $0x0F0F0F0F0F0F0F0F, %r10
        movabsq $0x0101010101010101, %r11

        /* n >= 1, so the loop always executes at least once. */
        .p2align 4
.Ltop:
        movq    (%rsi), %rax            /* v = a[i]                          */

        /* v = v - ((v >> 1) & 0x55...)   -> 2-bit counts */
        movq    %rax, %rcx
        shrq    $1, %rcx
        andq    %r8, %rcx
        subq    %rcx, %rax

        /* v = (v & 0x33...) + ((v >> 2) & 0x33...)   -> 4-bit counts */
        movq    %rax, %rcx
        shrq    $2, %rcx
        andq    %r9, %rcx
        andq    %r9, %rax
        addq    %rcx, %rax

        /* v = (v + (v >> 4)) & 0x0F...   -> 8-bit counts */
        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        andq    %r10, %rax

        /* v = (v * 0x01...) >> 56        -> total in the top byte */
        imulq   %r11, %rax
        shrq    $56, %rax

        movq    %rax, (%rdx)            /* counts[i] = popcount(a[i])        */

        addq    $8, %rsi                /* advance a                          */
        addq    $8, %rdx                /* advance counts                     */
        decq    %rdi                    /* --n                                */
        jnz     .Ltop

        ret
        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
