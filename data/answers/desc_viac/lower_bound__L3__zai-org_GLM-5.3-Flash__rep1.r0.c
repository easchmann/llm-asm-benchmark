#include <math.h>

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long k = 0; k < q; ++k) {
        long key = keys[k];
        long lo = 0;          /* invariant: all elements before lo are < key */
        long hi = n;          /* invariant: all elements at or after hi are >= key */
        /* Binary search for the first index in [lo, hi) whose element >= key. */
        while (lo < hi) {
            long mid = lo + (hi - lo) / 2;
            if (sorted[mid] < key) {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        idx[k] = lo;
    }
}
