/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * For each i from 0 to n-1:
 *     counts[i] <- popcount(a[i])
 *
 * Uses the classic bit-twiddling popcount algorithm with 64-bit
 * general-purpose registers.
 */

    .section .text
    .globl popcount
    .type  popcount, @function

popcount:
    /*
     * System V x86-64 calling convention:
     *   rdi = n        (number of elements)
     *   rsi = a        (pointer to input array)
     *   rdx = counts   (pointer to output array)
     */

    /* Load the four constant masks/multiplier into caller-saved
       registers. We only use caller-saved registers here, so no
       push/pop is needed. r8–r11 are all caller-saved. */

    /* r8 = 0x5555555555555555 */
    movq    $0x5555555555555555, %r8
    /* r9 = 0x3333333333333333 */
    movq    $0x3333333333333333, %r9
    /* r10 = 0x0f0f0f0f0f0f0f0f */
    movq    $0x0f0f0f0f0f0f0f0f, %r10
    /* r11 = 0x0101010101010101 */
    movq    $0x0101010101010101, %r11

    /*
     * Main loop: iterate over n elements.
     *   %rdi = remaining count
     *   %rsi = current pointer into a
     *   %rdx = current pointer into counts
     */

.Lloop:
    /* Load a[i] */
    movq    (%rsi), %rax          /* rax = v = a[i] */

    /* Step 1: count 1-bits in each 2-bit group.
     * v = v - ((v >> 1) & 0x5555...) */
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx             /* rcx = (v >> 1) & 0x5555... */
    subq    %rcx, %rax            /* rax = v - rcx  (2-bit counts) */

    /* Step 2: count 1-bits in each 4-bit group.
     * v = (v & 0x3333...) + ((v >> 2) & 0x3333...) */
    movq    %rax, %rcx
    andq    %r9, %rcx             /* rcx = v & 0x3333... */
    shrq    $2, %rax
    andq    %r9, %rax             /* rax = (v >> 2) & 0x3333... */
    addq    %rcx, %rax            /* rax = sum  (4-bit counts) */

    /* Step 3: count 1-bits in each 8-bit group.
     * v = (v + (v >> 4)) & 0x0F0F... */
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax            /* rax = 8-bit counts in low nibble of each byte */

    /* Step 4: horizontal sum via multiplication.
     * v = (v * 0x0101010101010101) >> 56
     *
     * After step 3, each byte of v holds a count 0..8.
     * Multiplying by 0x0101010101010101 and taking bits 56..63
     * of the 128-bit product yields the sum of all 8 bytes.
     *
     * The product is in rdx:rax. The sum we want is in the high
     * byte of the LOW 64-bit half, i.e., bits 56..63 of rax.
     * But wait: actually, let's think more carefully.
     *
     * v has 8 bytes: b0 b1 b2 b3 b4 b5 b6 b7 (b0 is least significant)
     * Multiplier:    01 01 01 01 01 01 01 01
     *
     * The 128-bit product's bits 56..63 come from the sum of
     * products that fall in that position. It can be shown that
     * bits 56..63 of the low 64 bits contain (b0+b1+...+b7) mod 256,
     * but since the sum is at most 64, it's just the sum.
     *
     * So: shrq $56, %rax gives the total.
     */
    mulq    %r11                  /* rdx:rax = rax * r11 */
    shrq    $56, %rax             /* rax = total bit count */

    /* Store the result */
    movq    %rax, (%rdx)

    /* Advance pointers */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jg      .Lloop

    ret
    .size  popcount, .-popcount
