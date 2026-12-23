/*
 * lower_bound(n, sorted, q, keys, idx)
 *
 *   sorted[0 .. n-1] : non-decreasing array of long (duplicates allowed)
 *   keys  [0 .. q-1] : query keys
 *   idx   [0 .. q-1] : output; idx[t] = index of the first element of sorted[]
 *                      that is >= keys[t], or n if there is none
 *
 * Pure C11, no standard-library headers are needed.
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    const unsigned long N = (unsigned long)n;
    const unsigned long Q = (unsigned long)q;

    for (unsigned long t = 0UL; t < Q; ++t) {
        const long key = keys[t];

        /* The answer lies in the half-open interval [lo, hi). */
        unsigned long lo = 0UL, hi = N;

        while (lo < hi) {
            const unsigned long mid = lo + ((hi - lo) >> 1);
            const long v = sorted[mid];            /* index is always inside [lo,hi) */

            /*
             * The reference computation is
             *
             *     if (v < key) lo = mid + 1; else hi = mid;
             *
             * Written with masks so the compiler cannot turn the comparison
             * into a predictable-free branch: with random data every
             * comparison is essentially a coin flip and the resulting
             * mispredictions dwarf everything else in the loop.
             *
             *     cond == 1 (v < key) -> lo = mid + 1, hi = hi
             *     cond == 0           -> lo = lo,       hi = mid
             */
            const unsigned long cond  = (unsigned long)(v < key);   /* 0 or 1      */
            const unsigned long mask  = 0UL - cond;                 /* 0 or ~0UL   */
            const unsigned long upper = mid + 1UL;

            lo = (upper & mask) | (lo   & ~mask);
            hi = (hi    & mask) | (mid  & ~mask);
        }

        idx[t] = (long)lo;
    }
}
