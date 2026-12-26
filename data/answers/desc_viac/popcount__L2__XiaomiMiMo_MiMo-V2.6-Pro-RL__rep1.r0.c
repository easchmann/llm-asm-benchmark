/* Population count, element-wise: counts[i] = number of set bits in a[i].
 *
 * Plain C11, no headers required. Uses an unrolled SWAR (broadword) bit
 * population count: 3 pair-wise summing stages over 64-bit words followed by
 * a multiply-by-0x0101...01 that broadcasts the byte sums to the top byte,
 * which is then extracted. No table, no header, no SIMD/asm.
 */

static unsigned long popcount64(unsigned long x)
{
    /* sum adjacent bit pairs into 2-bit fields */
    x = (x & 0x5555555555555555UL) + ((x >> 1) & 0x5555555555555555UL);
    /* sum adjacent 2-bit fields into 4-bit fields */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
    /* sum adjacent 4-bit fields into 8-bit fields (bytes) */
    x = (x & 0x0F0F0F0F0F0F0F0FUL) + ((x >> 4) & 0x0F0F0F0F0F0F0F0FUL);
    /* each byte now holds a value in [0,64]; sum the 8 bytes into the top byte */
    return (x * 0x0101010101010101UL) >> 56;
}

void popcount(long n, const unsigned long * restrict a, long * restrict counts)
{
    long i = 0;

    /* main loop: 4 elements at a time to cut loop overhead */
    for (; i + 4 <= n; i += 4) {
        unsigned long x0 = a[i];
        unsigned long x1 = a[i + 1];
        unsigned long x2 = a[i + 2];
        unsigned long x3 = a[i + 3];

        counts[i]     = (long)popcount64(x0);
        counts[i + 1] = (long)popcount64(x1);
        counts[i + 2] = (long)popcount64(x2);
        counts[i + 3] = (long)popcount64(x3);
    }

    /* tail: 0..3 remaining elements */
    for (; i < n; ++i) {
        counts[i] = (long)popcount64(a[i]);
    }
}
