/* call-id: 133819 */
void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; ++t) {
        long lo = 0;          /* invariant: all indices < lo have sorted < keys[t] */
        long hi = n;          /* invariant: all indices >= hi have sorted >= keys[t] */
        const long key = keys[t];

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
