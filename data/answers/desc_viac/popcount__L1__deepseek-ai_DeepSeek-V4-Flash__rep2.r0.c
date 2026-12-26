#include <math.h>

void popcount(long n, const unsigned long *a, long *counts) {
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];
        long cnt = 0;
        // Brian Kernighan's bit counting algorithm
        while (x) {
            x &= (x - 1);  // clear the least significant set bit
            cnt++;
        }
        counts[i] = cnt;
    }
}
