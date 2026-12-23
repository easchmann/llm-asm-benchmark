/* lower_bound: for each key t, compute
 *   idx[t] = min { i in [0,n] : i = n or sorted[i] >= keys[t] }
 * Plain C11, no headers required.
 */

static long lower_bound_one(const long *sorted, long n, long key)
{
    long lo = 0;
    long hi = n;

    /* For tiny arrays a straight scan is cheaper than a full binary search and
       its single data-dependent branch is predicted well. */
    if (n <= 16) {
        while (lo < hi && sorted[lo] < key) {
            ++lo;
        }
        return lo;
    }

    /* Branchless binary search: invariant is
     *   0 <= lo <= hi <= n,
     *   every i < lo satisfies sorted[i] < key,
     *   every i with lo <= i < hi is still a candidate.
     * The update selects either (lo = mid+1, hi = hi) or (lo = lo, hi = mid)
     * using arithmetic on the 0/1 condition instead of a branch. */
    while (lo < hi) {
        long mid = lo + ((hi - lo) >> 1);
        long v   = sorted[mid];
        long c   = (v < key);          /* 1 -> go right, 0 -> go left  */

        lo = lo + c * (mid + 1 - lo);
        hi = mid + c * (hi - mid);
    }

    return lo;   /* lo == hi == answer */
}

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    long t;

    for (t = 0; t < q; ++t) {
        idx[t] = lower_bound_one(sorted, n, keys[t]);
    }
}
