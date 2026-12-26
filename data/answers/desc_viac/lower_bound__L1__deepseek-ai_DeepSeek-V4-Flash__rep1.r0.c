#include <stddef.h>

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx) {
    for (long t = 0; t < q; ++t) {
        long target = keys[t];
        long lo = 0;
        long hi = n;  // hi is exclusive upper bound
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
