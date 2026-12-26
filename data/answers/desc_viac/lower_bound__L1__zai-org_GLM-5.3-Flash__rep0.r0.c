/* call-id: 982289 */
void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; t++) {
        long key = keys[t];
        long lo = 0;
        long hi = n; /* search in [lo, hi], invariant: sorted[lo-1] < key <= sorted[hi] candidates */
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
