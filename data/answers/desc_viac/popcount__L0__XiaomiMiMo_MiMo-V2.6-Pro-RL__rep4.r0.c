/*
 * popcount - element-wise population count of 64-bit words.
 *
 * Computes counts[i] = number of 1-bits in a[i] for i in [0, n).
 */

/* Portable constant-time SWAR bit counter for a 64-bit word. */
static inline unsigned long bitcount64(unsigned long x)
{
    /* Step 1: count bits within each 2-bit field -> field values 0..2. */
    x = x - ((x >> 1) & 0x5555555555555555UL);

    /* Step 2: merge pairs of 2-bit fields -> nibble values 0..4. */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

    /* Step 3: merge pairs of nibbles -> byte values 0..8 (fits, no carry). */
    x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;

    /* Step 4: add up the eight byte counts together in the low byte. */
    x = x + (x >> 8);
    x = x + (x >> 16);
    x = x + (x >> 32);

    return x & 0xFFUL;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    /* a and counts are known here not to overlap. */
    const unsigned long *restrict pa = a;
    long *restrict pc = counts;
    long i;

    for (i = 0; i < n; i++)
        pc[i] = (long)bitcount64(pa[i]);
}
