#include <math.h>

void popcount(long n, const unsigned long *a, long *counts) {
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];
        int c = 0;
        while (x) {
            c += x & 1;
            x >>= 1;
        }
        counts[i] = (long)c;
    }
}
