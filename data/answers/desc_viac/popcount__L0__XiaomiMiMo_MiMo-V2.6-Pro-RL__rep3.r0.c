/* popcount.c
 * ---------------------------------------------------------------------------
 *   void popcount(long n, const unsigned long *a, long *counts)
 *
 * For every i in [0, n), counts[i] receives the number of set bits of a[i].
 *
 * Plain C11, no headers are needed: on x86-64 Linux unsigned long is 64 bits.
 * ---------------------------------------------------------------------------
 */

/*
 * Counting the set bits of one 64 bit word:
 *
 *  - If the tool chain may emit the POPCNT instruction (gcc/clang define
 *    __POPCNT__ for -mpopcnt or for any -march that includes it), then
 *    __builtin_popcountll() lowers to that single instruction.
 *  - Otherwise a branch free SWAR implementation is used: three masking steps
 *    build up 4 bit counters, a single multiply sums them. SWAR costs about as
 *    much as the libgcc fallback of __builtin_popcountll(), but without the
 *    per-element function call.
 */
#if defined(__GNUC__) && defined(__POPCNT__)

#  define BITCOUNT64(v) ((long)__builtin_popcountll((unsigned long long)(v)))

#else

static inline unsigned long bitcount64_swar(unsigned long v)
{
    v = v - ((v >> 1) & 0x5555555555555555UL);
    v = (v & 0x3333333333333333UL) + ((v >> 2) & 0x3333333333333333UL);
    v = (v + (v >> 4)) & 0x0f0f0f0f0f0f0f0fUL;
    return (v * 0x0101010101010101UL) >> 56;
}

#  define BITCOUNT64(v) ((long)bitcount64_swar(v))

#endif

void popcount(long n, const unsigned long *a, long *counts)
{
    long i = 0;

    /* Main loop handles 4 words per iteration: less loop overhead, more
       instruction level parallelism. a and counts never overlap, so the
       stores cannot disturb later loads. */
    for (; i + 3 < n; i += 4) {
        counts[i]     = BITCOUNT64(a[i]);
        counts[i + 1] = BITCOUNT64(a[i + 1]);
        counts[i + 2] = BITCOUNT64(a[i + 2]);
        counts[i + 3] = BITCOUNT64(a[i + 3]);
    }

    /* Remainder / whole loop for very small n. */
    for (; i < n; i++) {
        counts[i] = BITCOUNT64(a[i]);
    }
}
