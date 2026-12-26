/* call-id: 979164 */
void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; ++t) {
        long key = keys[t];
        long lo = 0;
        long hi = n;
        /* invariant: all indices < lo have sorted < key,
           all indices >= hi have sorted >= key */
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
