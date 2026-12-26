/*
 * popcount - population count of every element of a[].
 *
 * Signature must be exactly:
 *   void popcount(long n, const unsigned long *a, long *counts)
 *
 * Plain C11, no external headers, no inline assembly, no intrinsics.
 */

/*
 * SWAR (SIMD-Within-A-Register) population count for one 64-bit word.
 *
 * Phase 1: replace each 2-bit field 00/01/10/11 by its bit count 0/1/2/3.
 * Phase 2: add adjacent 2-bit fields, giving 4-bit counts in [0,4].
 * Phase 3: add adjacent 4-bit fields, giving 8-bit counts in [0,8].
 * Phase 4: sum the eight 8-bit counts into the top byte via the byte
 *          multiplier 0x0101...01 (all arithmetic is modulo 2^64).
 */
static unsigned long popcount64(unsigned long x)
{
    x = x - ((x >> 1) & 0x5555555555555555UL);
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
    x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
    x = x * 0x0101010101010101UL;
    return (x >> 56) & 0xFFUL;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i = 0;

    /* Main loop, unrolled 8x to help the compiler schedule/interleave. */
    while (i + 8 <= n) {
        counts[i + 0] = (long)popcount64(a[i + 0]);
        counts[i + 1] = (long)popcount64(a[i + 1]);
        counts[i + 2] = (long)popcount64(a[i + 2]);
        counts[i + 3] = (long)popcount64(a[i + 3]);
        counts[i + 4] = (long)popcount64(a[i + 4]);
        counts[i + 5] = (long)popcount64(a[i + 5]);
        counts[i + 6] = (long)popcount64(a[i + 6]);
        counts[i + 7] = (long)popcount64(a[i + 7]);
        i += 8;
    }

    /* Remaining elements. */
    for (; i < n; i++) {
        counts[i] = (long)popcount64(a[i]);
    }
}
