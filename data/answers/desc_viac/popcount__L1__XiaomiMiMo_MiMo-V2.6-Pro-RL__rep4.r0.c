/* popcount.c
 *
 * Counts the number of 1-bits in each 64-bit element of an array.
 *
 * Portable C11, no inline assembly, no SIMD intrinsics, no headers needed.
 * Bit-twiddling (SWAR) popcount: works for any 64-bit unsigned long.
 */

static unsigned long popcount64(unsigned long x)
{
    /* Step 1: count bits in each 2-bit group (values 0..2).            */
    x = x - ((x >> 1) & 0x5555555555555555UL);

    /* Step 2: combine adjacent 2-bit groups -> 4-bit groups (0..4).    */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

    /* Step 3: combine adjacent 4-bit groups -> 8-bit sums (0..8).     */
    x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL;

    /* Step 4: sum the eight byte counts into the top byte.            */
    x = x * 0x0101010101010101UL;

    return x >> 56;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        counts[i] = (long)popcount64(a[i]);
    }
}
