#include <stddef.h>

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long i = 0; i < q; i++) {
        long key = keys[i];
        long lo = 0;
        long hi = n;
        /* Binary search: find first position with sorted[pos] >= key. */
        while (lo < hi) {
            long mid = lo + (hi - lo) / 2;
            if (sorted[mid] < key) {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        idx[i] = lo;
    }
}
