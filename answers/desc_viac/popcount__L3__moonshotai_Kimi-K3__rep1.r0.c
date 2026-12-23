/*
 * popcount.c
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * For each of the n elements of a, count the number of set bits in the
 * 64-bit value and store the result in the corresponding element of
 * counts. Plain C11, no intrinsics, no inline assembly.
 */

/* Count set bits in a 64-bit word using the branch-free SWAR method. */
static inline int popcount64(unsigned long x)
{
    /* 2-bit partial sums */
    x = x - ((x >> 1) & 0x5555555555555555UL);
    /* 4-bit partial sums */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
    /* 8-bit partial sums */
    x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
    /* Horizontal add of all 8 bytes; result lands in the top byte. */
    return (int)((x * 0x0101010101010101UL) >> 56);
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; i++) {
        counts[i] = (long)popcount64(a[i]);
    }
}
