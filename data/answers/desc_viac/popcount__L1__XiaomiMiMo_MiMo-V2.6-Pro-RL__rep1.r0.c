/* popcount: counts the number of 1-bits in each 64-bit word of a[].
 *
 * Implementation notes:
 *   - Uses branch-free SWAR ("SIMD within a register") arithmetic:
 *     fold 64 -> 32 -> 16 -> 8 bits of counts, then sum the 8 byte
 *     counts via a multiply by 0x0101_0101_0101_0101 and take the top
 *     byte (the total is at most 64, so it fits in a byte).
 *   - All arithmetic is on `unsigned long`, which is 64-bit on
 *     x86-64 Linux, so overflow behaviour is well defined.
 *   - No libraries, no intrinsics, no inline assembly.
 */

static inline unsigned long bit_count(unsigned long x)
{
    /* pair-wise bit counts in each 2-bit field (values 0..2) */
    x = x - ((x >> 1) & 0x5555555555555555UL);
    /* nibble-wise sums (values 0..4) */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
    /* byte-wise sums (values 0..8) */
    x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
    /* horizontal sum of the 8 bytes -> top byte */
    return (x * 0x0101010101010101UL) >> 56;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;
    unsigned long x0, x1, x2, x3;

    if (n <= 0) {
        return;
    }

    /* Main loop, unrolled 4x to cut loop overhead; GCC can also
       vectorize this straight-line code on its own. */
    for (i = 0; (unsigned long)i + 3UL < (unsigned long)n; i += 4L) {
        x0 = a[i];
        x1 = a[i + 1L];
        x2 = a[i + 2L];
        x3 = a[i + 3L];

        counts[i]          = (long)bit_count(x0);
        counts[i + 1L]     = (long)bit_count(x1);
        counts[i + 2L]     = (long)bit_count(x2);
        counts[i + 3L]     = (long)bit_count(x3);
    }

    /* Tail: 0..3 remaining elements. */
    for (; i < n; ++i) {
        counts[i] = (long)bit_count(a[i]);
    }
}
