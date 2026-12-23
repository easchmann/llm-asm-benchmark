#include <math.h>

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx) {
    for (long k = 0; k < q; k++) {
        long key = keys[k];
        long lo = 0;
        long hi = n;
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
