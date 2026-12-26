#include <stdlib.h>

void popcount(long n, const unsigned long *a, long *counts) {
    for (long i = 0; i < n; i++) {
        unsigned long v = a[i];
        long cnt = 0;
        while (v) {
            cnt += (v & 1UL);
            v >>= 1;
        }
        counts[i] = cnt;
    }
}
