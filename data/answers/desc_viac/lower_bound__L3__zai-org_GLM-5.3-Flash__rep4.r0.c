#include <stddef.h>

/* For each key, find the first position i in sorted such that sorted[i] >= key,
   or n if no such element exists. */
void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long k = 0; k < q; ++k) {
        long key = keys[k];

        long lo = 0;          /* invariant: all elements before lo are < key */
        long hi = n;          /* invariant: all elements at/after hi are >= key (vacuously true at start) */

        while (lo < hi) {
            long mid = lo + (hi - lo) / 2;
            if (sorted[mid] < key)
                lo = mid + 1;
            else
                hi = mid;
        }

        idx[k] = lo;
    }
}
