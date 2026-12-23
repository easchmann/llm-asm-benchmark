    .text
    .globl popcount
    .type popcount, @function

/* void popcount(long n, const unsigned long *a, long *counts)
 * rdi = n, rsi = a, rdx = counts
 */
popcount:
    /* constants used by the SWAR bit count */
    movabsq $0x5555555555555555, %r8    /* 0101... pairs */
    movabsq $0x3333333333333333, %r9    /* 0011... nibbles */
    movabsq $0x0F0F0F0F0F0F0F0F, %r10   /* 00001111... bytes */
    movabsq $0x0101010101010101, %r11   /* horizontal sum multiplier */

.Lpopcount_loop:
    movq (%rsi), %rax                   /* v = a[i] */

    /* v = v - ((v >> 1) & 0x5555...)  -> 2-bit counts */
    movq %rax, %rcx
    shrq $1, %rcx                       /* logical: unsigned shift */
    andq %r8, %rcx
    subq %rcx, %rax

    /* v = (v & 0x3333...) + ((v >> 2) & 0x3333...)  -> 4-bit counts */
    movq %rax, %rcx
    shrq $2, %rcx
    andq %r9, %rax
    andq %r9, %rcx
    addq %rcx, %rax

    /* v = (v + (v >> 4)) & 0x0F0F...  -> 8-bit counts */
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    /* v = (v * 0x0101...) >> 56  -> total in low byte */
    imulq %r11, %rax
    shrq $56, %rax                      /* logical: 0 <= count <= 64 */

    movq %rax, (%rdx)                   /* counts[i] = v */

    addq $8, %rsi                       /* advance a */
    addq $8, %rdx                       /* advance counts */
    decq %rdi
    jnz .Lpopcount_loop

    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
