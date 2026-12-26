void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; ++t) {
        long key = keys[t];
        long lo = 0;
        long hi = n; /* search interval [lo, hi) */

        /* Invariant: sorted[i] < key for all i < lo,
           and (i == n or sorted[i] >= key) for all i >= hi. */
        while (lo < hi) {
            long mid = lo + (hi - lo) / 2;
            if (sorted[mid] < key)
                lo = mid + 1;
            else
                hi = mid;
        }

        idx[t] = lo;
    }
}
