void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; t++) {
        long lo = 0;
        long hi = n; /* search range is [lo, hi) within [0, n] */
        long key = keys[t];
        while (lo < hi) {
            long mid = lo + (hi - lo) / 2;
            if (sorted[mid] < key)
                lo = mid + 1;
            else
                hi = mid;
        }
        /* lo == hi is the smallest i with i == n or sorted[i] >= key */
        idx[t] = lo;
    }
}
