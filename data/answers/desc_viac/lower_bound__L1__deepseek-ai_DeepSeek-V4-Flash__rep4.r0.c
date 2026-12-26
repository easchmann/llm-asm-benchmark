#include <math.h>

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx) {
    for (long t = 0; t < q; t++) {
        long key = keys[t];
        long low = 0;
        long high = n;
        while (low < high) {
            long mid = low + (high - low) / 2;
            if (sorted[mid] < key) {
                low = mid + 1;
            } else {
                high = mid;
            }
        }
        idx[t] = low;
    }
}
