void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; t++) {
        long key = keys[t];
        long lo = 0;
        long hi = n;
        /* Invariant: answer is in [lo, hi].
           All elements before lo are < key, so the answer is >= lo. */
        while (lo < hi) {
            long mid = lo + (hi - lo) / 2;
            if (sorted[mid] < key) {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        idx[t] = lo;
    }
}
