#include <math.h>

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx) {
    for (long t = 0; t < q; t++) {
        long target = keys[t];
        long lo = 0, hi = n; // invariant: sorted[lo-1] < target (if lo>0), sorted[hi] >= target (if hi<n)
        while (lo < hi) {
            long mid = lo + (hi - lo) / 2;
            if (sorted[mid] < target) {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        idx[t] = lo;
    }
}
