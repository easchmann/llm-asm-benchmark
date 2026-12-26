void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        /* SWAR (SIMD within a register) bit count for one 64-bit word.
         * Pure standard C11: no intrinsics, no inline assembly. */
        unsigned long x = a[i];

        /* Count bits in each 2-bit field. */
        x = x - ((x >> 1) & 0x5555555555555555UL);

        /* Sum pairs into 4-bit fields. */
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

        /* Sum nibbles into bytes. */
        x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;

        /* Horizontal sum of the 8 bytes via multiply; result in top byte. */
        counts[i] = (long)((x * 0x0101010101010101UL) >> 56);
    }
}
