/* call-id: 512895 */
/*
 * popcount.c
 *
 * Counts the number of set bits (population count) in each 64-bit
 * element of the input array using a SWAR (SIMD Within A Register)
 * bit-twiddling algorithm, which is pure standard C11 with no
 * intrinsics, builtins, or inline assembly.
 *
 * Assumes unsigned long is 64 bits (x86-64 LP64 Linux), as guaranteed
 * by the problem statement.
 */

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];

        /* Count bits in each 2-bit field: x - ((x >> 1) & 01) maps
         * each pair of bits to the number of set bits in that pair. */
        x = x - ((x >> 1) & 0x5555555555555555UL);

        /* Sum adjacent 2-bit fields into 4-bit fields. */
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

        /* Sum adjacent 4-bit fields into 8-bit fields. */
        x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL;

        /* Hierarchically fold 8-bit byte counts into the lowest byte:
         * each byte now holds a count <= 8, so no overflow occurs while
         * accumulating up to 64. */
        x += x >> 8;
        x += x >> 16;
        x += x >> 32;

        counts[i] = (long)(x & 0xffUL);
    }
}
