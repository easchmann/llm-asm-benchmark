/*
 * popcount - population count (number of set bits) of every element of
 * an array of 64-bit unsigned long words.
 *
 *     counts[i] = popcount(a[i]),   0 <= i < n
 *
 * Plain C11, no external headers, no intrinsics, no inline assembly.
 *
 * Idea: a branch-free SWAR ("SIMD within a register") bit-parallel
 * population count.  Six-bit-and-friends steps:
 *
 *   - x - ((x >> 1) & 010101...) leaves a count in each 2-bit field,
 *   - adding the two halves of each 4-bit field leaves a count in each
 *     4-bit field,
 *   - adding the two nibbles of each byte leaves a count (0..8) in each
 *     of the eight bytes,
 *   - the eight per-byte counts are then summed with three shift-and-add
 *     steps into the top byte.  Every byte of the partial sums stays in
 *     the range 0..64 (the total number of bits), so no carry can spill
 *     into a neighbouring byte and the plain adds are exact.
 */

static inline long bitcount64(unsigned long x)
{
    /* Count the bits inside each 2-bit field (values 0..2). */
    x = x - ((x >> 1) & 0x5555555555555555UL);

    /* Count the bits inside each 4-bit field (values 0..4). */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

    /* Count the bits inside each byte (values 0..8, they fit in the low
       nibble of the byte, hence the 0x0f0f0f... mask). */
    x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;

    /* Sum the eight per-byte counts into the most significant byte. */
    x += x >> 8;
    x += x >> 16;
    x += x >> 32;

    return (long)(x >> 56);
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; ++i) {
        counts[i] = bitcount64(a[i]);
    }
}
