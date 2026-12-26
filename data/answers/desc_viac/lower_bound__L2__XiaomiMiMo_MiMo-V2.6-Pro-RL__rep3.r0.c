/*
 * lower_bound over arrays of long.
 *
 * For each key it computes
 *     idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
 *
 * Implementation notes:
 *  - plain C11, no library headers required at all;
 *  - one branchless binary search per key: the per-level direction is
 *    selected with an all-ones mask instead of a jump, so the CPU does not
 *    pay a branch-misprediction penalty at the ~log2(n) levels of the search
 *    (which is the dominant cost when the searches walk through memory
 *    across cache lines);
 *  - the q independent queries are processed in a single streaming loop
 *    over `keys` and `idx`, which the hardware prefetchers track well, while
 *    all accesses to `sorted` are the inherent logarithmic search accesses.
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    long t;

    for (t = 0; t < q; ++t) {
        const long key = keys[t];
        long lo = 0L;
        long hi = n;

        /* Invariant: the answer lies in [lo, hi). */
        while (lo < hi) {
            const long mid = lo + ((hi - lo) >> 1);
            const long v = sorted[mid];

            /* mask is all-ones when the answer is in (mid, hi), else zero. */
            const long mask = -(long)(v < key);

            /* lo = (v < key) ? mid + 1 : lo */
            lo = ((mid + 1L) & mask) | (lo & ~mask);
            /* hi = (v < key) ? hi      : mid */
            hi = (hi & mask) | (mid & ~mask);
        }

        idx[t] = lo;
    }
}
