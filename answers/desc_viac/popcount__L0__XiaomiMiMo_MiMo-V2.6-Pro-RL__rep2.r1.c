/*
 * popcount.c
 *
 *   void popcount(long n, const unsigned long *a, long *counts)
 *
 * For every i in [0, n) the number of set bits of a[i] is written to counts[i].
 *
 * Plain C11: no headers, no inline assembly, no compiler/SIMD intrinsics.
 *
 * The per-word population count is computed with the classical SWAR
 * ("SIMD within a register") reduction:
 *
 *   1) x = v - ((v >> 1) & 0x5555...)   -> 2-bit fields hold the bit sums
 *   2) x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
 *                                         -> 4-bit fields hold the bit sums
 *   3) x = (x + (x >> 4)) & 0x0F0F...    -> 8-bit fields hold the bit sums
 *   4) x = x * 0x0101...                 -> the grand sum ends up in the
 *                                           most significant byte
 *
 * Each byte counter is at most 8 and there are at most 8 of them, so the
 * final sum is at most 64 and the multiplication produces no carries at
 * all; shifting the result by W-8 bits yields the exact answer.
 *
 * The previous version of this file used incorrect shift amounts (32, 16,
 * 8 instead of 1, 2, 4) for the pairwise reductions, which produced wrong
 * counts.  All shifts below are in *bit* positions and are therefore 1, 2
 * and 4; only the final shift is W-8 (= 56 on x86-64).
 */

/*
 * Number of set bits of a single machine word.
 *
 * The masks are built from ~0UL so the code is independent of the word
 * width; every constant is a compile-time constant and the reductions are
 * branch free.
 */
static inline unsigned long word_popcount(unsigned long v)
{
    const unsigned long m1 = ~0UL / 3UL;          /* 0x5555...5555 */
    const unsigned long m2 = ~0UL / 5UL;          /* 0x3333...3333 */
    const unsigned long m3 = ~0UL / 17UL;         /* 0x0F0F...0F0F */
    const unsigned long m4 = ~0UL / 255UL;        /* 0x0101...0101 */
    const unsigned long sh = sizeof(unsigned long) * 8 - 8;  /* W - 8 */

    unsigned long x;

    /* bit sums inside every 2-bit field */
    x = v - ((v >> 1) & m1);
    /* bit sums inside every 4-bit field */
    x = (x & m2) + ((x >> 2) & m2);
    /* bit sums inside every byte */
    x = (x + (x >> 4)) & m3;
    /* add all byte counters; total lands in the most significant byte */
    x *= m4;

    return x >> sh;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i = 0;

    /* Four words per iteration: fewer loop branches, same work.
     * n >= 1 is guaranteed; the bound i + 4 cannot overflow for any
     * realizable array length. */
    for (; i + 4 <= n; i += 4) {
        unsigned long v0 = a[i];
        unsigned long v1 = a[i + 1];
        unsigned long v2 = a[i + 2];
        unsigned long v3 = a[i + 3];

        counts[i]     = (long)word_popcount(v0);
        counts[i + 1] = (long)word_popcount(v1);
        counts[i + 2] = (long)word_popcount(v2);
        counts[i + 3] = (long)word_popcount(v3);
    }

    /* Remaining 0..3 elements. */
    for (; i < n; ++i)
        counts[i] = (long)word_popcount(a[i]);
}
