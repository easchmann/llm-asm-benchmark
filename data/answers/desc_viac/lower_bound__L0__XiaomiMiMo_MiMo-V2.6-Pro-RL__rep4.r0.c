void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    /* The three arrays are known not to overlap, so restrict-qualified local
       copies let the compiler keep the search state in registers safely. */
    const long * const restrict s   = sorted;
    const long * const restrict k   = keys;
    long *       const restrict out = idx;
    const long N = n;

    for (long t = 0; t < q; ++t) {
        const long key = k[t];
        long lo = 0;
        long hi = N;

        while (lo < hi) {
            long mid = lo + ((hi - lo) >> 1);
            if (s[mid] < key)
                lo = mid + 1;
            else
                hi = mid;
        }

        out[t] = lo;
    }
}
