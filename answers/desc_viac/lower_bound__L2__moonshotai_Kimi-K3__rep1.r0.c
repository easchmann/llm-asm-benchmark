void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    long t;

    for (t = 0; t < q; ++t) {
        long lo = 0;
        long hi = n;
        long key = keys[t];

        while (lo < hi) {
            long mid = lo + (hi - lo) / 2;

            if (sorted[mid] >= key) {
                hi = mid;
            } else {
                lo = mid + 1;
            }
        }

        idx[t] = lo;
    }
}
