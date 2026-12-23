#include <stddef.h>

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long j = 0; j < q; ++j) {
        long key = keys[j];
        long lo = 0;      /* invariant: all elements before lo are < key (i.e., not yet proven >= key) */
        long len = n;     /* search in half-open range [lo, lo + len) */
        while (len > 0) {
            long half = len >> 1;
            long mid = lo + half;
            if (sorted[mid] < key) {
                lo = mid + 1;
                len -= half + 1;
            } else {
                len = half;
            }
        }
        idx[j] = lo;
    }
}
