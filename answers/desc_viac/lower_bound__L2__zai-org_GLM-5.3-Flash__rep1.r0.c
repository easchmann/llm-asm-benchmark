#include <stddef.h>

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; ++t) {
        long key = keys[t];
        long lo = 0;
        long hi = n;
        /* Branchless-style binary search: for each candidate range,
           probe the midpoint; if sorted[mid] < key, the answer lies
           strictly above mid, otherwise at or below mid. */
        while (lo < hi) {
            long mid = lo + ((hi - lo) >> 1);
            /* branchless conditional update */
            long newLo = mid + 1;
            if (sorted[mid] >= key) {
                newLo = lo; /* answer is at mid or left of it */
                hi = mid;
            } else {
                lo = newLo; /* answer is right of mid */
            }
        }
        idx[t] = lo;
    }
}
