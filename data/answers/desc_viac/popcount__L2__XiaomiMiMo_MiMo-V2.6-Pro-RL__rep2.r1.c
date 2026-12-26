/*
 * popcount - population count (number of set bits) of every element of
 * an array of 64-bit unsigned long words.
 *
 *     counts[i] = popcount(a[i]),   0 <= i < n
 *
 * Plain C11, no external headers, no inline assembly, no SIMD intrinsics.
 *
 * Idea: a branch-free SWAR ("SIMD within a register") bit-parallel
 * population count.
 *
 *   - x - ((x >> 1) & 010101...) leaves a count in each 2-bit field,
 *   - adding the two halves of each 4-bit field leaves a count in each
 *     4-bit field,
 *   - adding the two nibbles of each byte leaves a count (0..8) in each
 *     of the eight bytes,
 *   - the eight per-byte counts are then summed with three shift-and-add
 *     steps.  After those steps the total (0..64) sits in the LEAST
 *     significant byte; every partial sum is bounded by 64, so no carry
 *     can escape a byte field and the adds are exact.
 */

static long popcount64(unsigned long x)
{
    /* Number of set bits inside each 2-bit field (values 0..2). */
    x = x - ((x >> 1) & 0x5555555555555555UL);

    /* Number of set bits inside each 4-bit field (values 0..4). */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

    /* Number of set bits inside each byte (values 0..8; each count fits
       in the low nibble of its byte, hence the 0x0f0f0f... mask). */
    x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;

    /* Horizontally add the eight per-byte counts; the total ends up in
       the low byte of x. */
    x += x >> 8;
    x += x >> 16;
    x += x >> 32;

    return (long)(x & 0xFFUL);
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; ++i) {
        counts[i] = popcount64(a[i]);
    }
}
