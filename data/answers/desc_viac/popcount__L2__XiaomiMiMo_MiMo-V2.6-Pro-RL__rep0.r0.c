/* popcount.c
 *
 * counts[i] = number of set bits in a[i], 0 <= i < n.
 *
 * Uses a branch-free SWAR (SIMD-within-a-register) bit counting idiom, so the
 * loop is auto-vectorised by gcc while remaining plain portable C11.
 */

_Static_assert(sizeof(unsigned long) == 8,
               "this implementation assumes 64-bit unsigned long");

/* Population count of a 64-bit word (standard parallel bit-counting). */
static inline unsigned long popcount64(unsigned long x)
{
    x = x - ((x >> 1) & 0x5555555555555555UL);               /* pairs of bits  */
    x = (x & 0x3333333333333333UL) +
        ((x >> 2) & 0x3333333333333333UL);                   /* nibble counts  */
    x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL;               /* byte counts    */
    return (x * 0x0101010101010101UL) >> 56;                 /* sum the bytes  */
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; ++i) {
        counts[i] = (long)popcount64(a[i]);
    }
}
