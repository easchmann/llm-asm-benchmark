#include <stdint.h>

void popcount(long n, const unsigned long *a, long *counts) {
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];
        long count = 0;
        // Standard bit-counting loop: clear lowest set bit repeatedly
        while (x) {
            x &= (x - 1);
            count++;
        }
        counts[i] = count;
    }
}
