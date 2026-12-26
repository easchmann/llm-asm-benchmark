#include <stddef.h>

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; t++) {
        long key = keys[t];
        long lo = 0;      /* invariant: all indices < lo have sorted < key (or lo == 0) */
        long hi = n;      /* invariant: sorted[hi..n-1] >= key fails check; answer in [lo, hi] */

        /* Binary search for the smallest index i with i == n or sorted[i] >= key. */
        while (lo < hi) {
            /* Midpoint computed without overflow. */
            long mid = lo + (long)(((unsigned long)(hi) - (unsigned long)(lo)) >> 1);
            if (sorted[mid] < key) {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        idx[t] = lo;
    }
}
