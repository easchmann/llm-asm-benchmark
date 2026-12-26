/*
 * popcount.c
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * For every index i in [0, n) the number of set bits in the 64-bit word a[i]
 * is written to counts[i].
 *
 * Plain C11.  No inline assembly, no SIMD intrinsics, no libc includes.
 */

/* The SWAR fallback below assumes the 64-bit unsigned long of x86-64 LP64. */
_Static_assert(sizeof(unsigned long) == 8,
               "popcount(): this implementation requires a 64-bit unsigned long");

/* Number of set bits of a single 64-bit word. */
static inline unsigned long word_popcount(unsigned long x)
{
#if defined(__GNUC__) && defined(__POPCNT__)
    /*
     * The compiler targets a CPU with the hardware POPCNT instruction, so the
     * builtin lowers to a single POPCNT.  (Compiler builtin, not inline
     * assembly and not a SIMD intrinsic.)
     */
    return (unsigned long)__builtin_popcountl(x);
#else
    /*
     * Portable, branch-free SWAR accumulation:
     *   step 1: each 2-bit field  holds the count of its 2 bits
     *   step 2: each 4-bit field  holds the count of its 4 bits
     *   step 3: each 8-bit field  holds the count of its 8 bits  (value <= 8)
     *   step 4: sum the eight bytes; the total ends up in the top byte.
     */
    x = x - ((x >> 1) & 0x5555555555555555UL);
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
    x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL;
    return (x * 0x0101010101010101UL) >> 56;
#endif
}

void popcount(long n, const unsigned long *a, long *counts)
{
    /* The caller guarantees that a and counts do not overlap; telling the
       compiler so lets it schedule loads and stores freely. */
    const unsigned long *restrict pa = a;
    long *restrict pc = counts;
    long i;

    /* Main loop, unrolled 8x: eight independent words of work per iteration
       keeps the load/popcount/store pipeline full.
       (i <= n - 8 is used instead of i + 8 <= n to avoid overflow.) */
    for (i = 0; i <= n - 8; i += 8) {
        unsigned long c0 = word_popcount(pa[i + 0]);
        unsigned long c1 = word_popcount(pa[i + 1]);
        unsigned long c2 = word_popcount(pa[i + 2]);
        unsigned long c3 = word_popcount(pa[i + 3]);
        unsigned long c4 = word_popcount(pa[i + 4]);
        unsigned long c5 = word_popcount(pa[i + 5]);
        unsigned long c6 = word_popcount(pa[i + 6]);
        unsigned long c7 = word_popcount(pa[i + 7]);

        pc[i + 0] = (long)c0;
        pc[i + 1] = (long)c1;
        pc[i + 2] = (long)c2;
        pc[i + 3] = (long)c3;
        pc[i + 4] = (long)c4;
        pc[i + 5] = (long)c5;
        pc[i + 6] = (long)c6;
        pc[i + 7] = (long)c7;
    }

    /* Tail: the remaining n % 8 elements. */
    for (; i < n; ++i) {
        pc[i] = (long)word_popcount(pa[i]);
    }
}
