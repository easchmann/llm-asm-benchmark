#include <math.h>

void popcount(long n, const unsigned long *a, long *counts) {
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];
        long cnt = 0;
        // Brian Kernighan's algorithm: count bits by clearing lowest set bit
        while (x) {
            x &= (x - 1);
            cnt++;
        }
        counts[i] = cnt;
    }
}
