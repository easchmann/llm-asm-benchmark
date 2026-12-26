/* popcount.c
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * For each i in [0, n): counts[i] = number of set bits in the 64-bit
 * word a[i].  a and counts must not overlap (they are assumed not to).
 *
 * Pure standard C11 (SWAR bit-twiddling popcount), no library headers,
 * no inline assembly, no intrinsics -- gcc on x86-64 handles the rest.
 */

static inline unsigned long popcnt64(unsigned long x)
{
    /* Work in a guaranteed 64-bit type so the constants are exact. */
    unsigned long long v = (unsigned long long)x;

    /* Parallel bit-counting: add neighbouring bits... */
    v = v - ((v >> 1) & 0x5555555555555555ULL);
    /* ...then pairs of bits... */
    v = (v & 0x3333333333333333ULL) + ((v >> 2) & 0x3333333333333333ULL);
    /* ...then nibbles... */
    v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0FULL;
    /* ...then bytes: each byte holds the count of its original byte,
       and the horizontal sum lands in the most significant byte. */
    return (unsigned long)((v * 0x0101010101010101ULL) >> 56);
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; i++) {
        counts[i] = (long)popcnt64(a[i]);
    }
}
