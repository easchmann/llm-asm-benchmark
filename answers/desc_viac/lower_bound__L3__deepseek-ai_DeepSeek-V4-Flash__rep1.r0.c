#include <math.h>

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx) {
    for (long i = 0; i < q; ++i) {
        long lo = 0;
        long hi = n;  // exclusive upper bound
        long target = keys[i];
        
        // Binary search for first element >= target
        while (lo < hi) {
            long mid = lo + (hi - lo) / 2;
            if (sorted[mid] < target) {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        idx[i] = lo;
    }
}
