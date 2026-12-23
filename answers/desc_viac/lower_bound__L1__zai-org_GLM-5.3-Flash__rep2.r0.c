#include <math.h>

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; ++t) {
        long key = keys[t];
        long lo = 0;          /* invariant: sorted[lo-1] < key (or lo == 0) */
        long hi = n;          /* invariant: hi == n or sorted[hi] >= key    */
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
