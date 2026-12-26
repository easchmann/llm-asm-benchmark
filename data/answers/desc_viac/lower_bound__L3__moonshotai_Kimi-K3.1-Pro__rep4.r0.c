void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long j = 0; j < q; ++j) {
        const long key = keys[j];
        long lo = 0;
        long hi = n;

        while (lo < hi) {
            const long mid = lo + (hi - lo) / 2;

            if (sorted[mid] < key)
                lo = mid + 1;
            else
                hi = mid;
        }

        idx[j] = lo;
    }
}
