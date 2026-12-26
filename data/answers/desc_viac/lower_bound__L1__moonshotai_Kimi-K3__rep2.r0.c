void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; t++) {
        long k = keys[t];
        long lo = 0;
        long len = n;
        while (len > 0) {
            long half = len >> 1;
            long mid = lo + half;
            if (sorted[mid] < k) {
                lo = mid + 1;
                len -= half + 1;
            } else {
                len = half;
            }
        }
        idx[t] = lo;
    }
}
