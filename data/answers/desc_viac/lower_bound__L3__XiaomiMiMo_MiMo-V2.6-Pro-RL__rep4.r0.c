/* lower_bound.c
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * For each key k in keys[0..q-1], stores in idx[i] the smallest index j in
 * [0, n] such that sorted[j] >= k (or n when no such j exists).
 *
 * sorted is non-decreasing and may contain duplicates; keys/idx hold q longs;
 * the arrays do not overlap; n, q >= 1.
 *
 * The inner search uses a branchless index-updating loop, which works well
 * because comparison outcomes in binary search are essentially random and
 * would otherwise cause a misprediction on nearly every iteration.
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    long i;

    for (i = 0; i < q; ++i) {
        const long key = keys[i];
        long lo = 0;      /* current candidate interval is [lo, lo + len) */
        long len = n;

        while (len > 0) {
            const long half  = len >> 1;     /* len = 2*half or 2*half + 1 */
            const long probe = lo + half;    /* lo <= probe < lo + len     */
            const long less  = (long)(sorted[probe] < key);  /* 0 or 1     */

            /* If sorted[probe] < key, the answer must lie at probe+1 or
             * later and len-half-1 elements remain to the right of probe;
             * otherwise the answer lies within the left half. */
            lo  = less ? probe + 1 : lo;
            len = less ? (len - half - 1) : half;
        }

        idx[i] = lo;
    }
}
