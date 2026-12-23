/* lower_bound: for each query key, find the smallest index i in [0, n]
 * such that sorted[i] >= key (or i = n if no such element exists).
 *
 * call-id: 888179
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; ++t) {
        long key = keys[t];
        long lo = 0;
        long hi = n;          /* search in [lo, hi] */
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
