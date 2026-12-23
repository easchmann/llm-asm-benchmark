/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * For each i from 0 to n-1:
 *     counts[i] <- popcount(a[i])
 *
 * Uses the classic bit-twiddling popcount algorithm with 64-bit
 * general-purpose registers.  Only SSE2/AVX/AVX2 are permitted but
 * not needed here.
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

    /* Load the four constant masks/multiplier into callee-saved-free
       registers.  We only use caller-saved registers here, so no
       push/pop is needed.  r8–r11 are all caller-saved. */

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
     * The top byte of the 128-bit product contains the sum of all
     * eight 8-bit counts.  Since each 8-bit count is ≤ 8, the sum is
     * ≤ 64, which fits in a byte.  We use mulq which produces a
     * 128-bit result in rdx:rax; the high 64 bits are in rdx.
     * Actually: v * 0x0101... where v has 8 bytes each holding a
     * count 0..8.  The product's bits 56..63 (in the low 64 bits of
     * the 128-bit result) hold the sum.  But wait — let me reconsider.
     *
     * The standard trick: after step 3, each byte of v holds the
     * number of set bits in that byte (0..8).  We multiply v by
     * 0x0101010101010101.  The result is 128 bits.  The top byte of
     * the LOW 64-bit half (i.e., bits 56-63 of the low 64 bits)
     * contains the sum of all eight bytes.
     *
     * With mulq:  %rdx:%rax = %rax * %r11
     * The low 64 bits are in %rax, high 64 bits in %rdx.
     * The sum we want is in bits 56..63 of %rax (the low 64 bits).
     * So:  shrq $56, %rax  gives us the sum in the low 8 bits.
     */
    mulq    %r11                  /* rdx:rax = rax * r11 */
    shrq    $56, %rax             /* rax = (product >> 56) = total bit count */

    /* Store the result (zero-extended to 64 bits, which is correct
       since the count is 0..64 and fits in the low byte, with the
       upper 56 bits zero). */
    movq    %rax, (%rdx)

    /* Advance pointers */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jg      .Lloop

    ret
    .size  popcount, .-popcount
