/*
 * popcount.c
 *
 *   void popcount(long n, const unsigned long *a, long *counts)
 *
 * Computes for every i in [0, n) the number of 1 bits of a[i] and writes it
 * to counts[i].
 *
 * Plain C11: no headers, no inline assembly, no compiler/SIMD intrinsics.
 * The population count of each machine word is obtained with the classic
 * SWAR ("SIMD within a register") bit-summing trick, which is branch free,
 * needs no lookup table and is independent of the machine word size.
 */

/*
 * Return the number of set bits of a single machine word.
 *
 * The masks/shifts are derived from sizeof(unsigned long) so that the code
 * also works on word sizes other than 64 bits (on x86-64 Linux they evaluate
 * to 0x5555555555555555, 0x3333333333333333, 0x0F0F0F0F0F0F0F0F,
 * 0x0101010101010101 and shifts 32, 16, 8, 56).  Every constant is a
 * compile time constant, so the whole reduction is constant folded.
 */
static inline unsigned long word_popcount(unsigned long v)
{
    const unsigned long m1  = ~0UL / 3UL;                    /* 0x5555... */
    const unsigned long m2  = ~0UL / 5UL;                    /* 0x3333... */
    const unsigned long m3  = ~0UL / 17UL;                   /* 0x0F0F... */
    const unsigned long m4  = ~0UL / 255UL;                  /* 0x0101... */
    const unsigned long s1  = sizeof(unsigned long) * 4;     /* W / 2     */
    const unsigned long s2  = sizeof(unsigned long) * 2;     /* W / 4     */
    const unsigned long s3  = sizeof(unsigned long);         /* W / 8     */
    const unsigned long s4  = sizeof(unsigned long) * 8 - 8; /* W - 8     */

    unsigned long x;

    /* count bits in each 2-bit field  */
    x = v - ((v >> s1) & m1);
    /* count bits in each 4-bit field  */
    x = (x & m2) + ((x >> s2) & m2);
    /* count bits in each 8-bit field  */
    x = (x + (x >> s3)) & m3;
    /* add all eight byte counters; the total lands in the most significant
     * byte (the sum is at most W <= 255, so nothing is lost)               */
    x *= m4;

    return x >> s4;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;
    long limit;

    i = 0;

    /* Four words per iteration: same work, far fewer loop branches.
     * n >= 1, therefore n - 3 cannot underflow and the test cannot
     * overflow signed arithmetic either. */
    limit = n - 3;
    for (; i < limit; i += 4) {
        unsigned long v0 = a[i];
        unsigned long v1 = a[i + 1];
        unsigned long v2 = a[i + 2];
        unsigned long v3 = a[i + 3];

        counts[i]     = (long)word_popcount(v0);
        counts[i + 1] = (long)word_popcount(v1);
        counts[i + 2] = (long)word_popcount(v2);
        counts[i + 3] = (long)word_popcount(v3);
    }

    /* Finish the remaining 0..3 elements. */
    for (; i < n; ++i)
        counts[i] = (long)word_popcount(a[i]);
}
