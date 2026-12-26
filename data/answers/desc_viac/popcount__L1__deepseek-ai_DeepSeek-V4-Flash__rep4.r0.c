#include <math.h>

void popcount(long n, const unsigned long *a, long *counts) {
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];
        long count = 0;
        while (x) {
            x &= (x - 1);  // clear the lowest set bit
            count++;
        }
        counts[i] = count;
    }
}
