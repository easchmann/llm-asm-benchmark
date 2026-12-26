#include <math.h>

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx) {
    for (long i = 0; i < q; ++i) {
        long low = 0;
        long high = n;
        // binary search: find first position where sorted[p] >= keys[i]
        while (low < high) {
            long mid = low + (high - low) / 2;
            if (sorted[mid] < keys[i]) {
                low = mid + 1;
            } else {
                high = mid;
            }
        }
        idx[i] = low;
    }
}
