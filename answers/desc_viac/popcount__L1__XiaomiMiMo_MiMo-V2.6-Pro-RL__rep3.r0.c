/*
 * popcount - count the number of set bits in each element of an array.
 *
 *   counts[i] = number of 1-bits in the 64-bit value a[i],  0 <= i < n
 *
 * Plain C11.  No inline assembly, no intrinsics, no standard headers needed.
 */

/* Portable popcount of a single 64-bit word (SWAR / Hamming weight). */
static inline unsigned long bitcount64(unsigned long x)
{
    /* Pairwise bit sums: each 2-bit field holds 0..2.               */
    x = x - ((x >> 1) & 0x5555555555555555UL);
    /* Sums over pairs: each 4-bit field holds 0..4.                 */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
    /* Sums over nibbles: each 8-bit field holds 0..8.               */
    x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
    /* Horizontally add the eight byte counters; the total ends up
       in the most significant byte.  Carries out of the top are
       shifted away.                                                */
    return (x * 0x0101010101010101UL) >> 56;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    /*
     * The buffers are documented not to overlap, so the restrict
     * qualifiers let the compiler auto-vectorize the loop.          */
    const unsigned long *restrict pa = a;
    long *restrict pc = counts;
    long i = 0;

    /* Unrolled main loop, 4 elements at a time. */
    for (; i + 3 < n; i += 4) {
        unsigned long v0 = pa[i    ];
        unsigned long v1 = pa[i + 1];
        unsigned long v2 = pa[i + 2];
        unsigned long v3 = pa[i + 3];

        long c0 = (long)bitcount64(v0);
        long c1 = (long)bitcount64(v1);
        long c2 = (long)bitcount64(v2);
        long c3 = (long)bitcount64(v3);

        pc[i    ] = c0;
        pc[i + 1] = c1;
        pc[i + 2] = c2;
        pc[i + 3] = c3;
    }

    /* Tail: n % 4 elements (and any odd leading element when n < 4). */
    for (; i < n; ++i)
        pc[i] = (long)bitcount64(pa[i]);
}
