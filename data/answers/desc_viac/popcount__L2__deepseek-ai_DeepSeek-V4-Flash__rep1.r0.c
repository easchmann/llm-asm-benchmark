#include <math.h>

void popcount(long n, const unsigned long *a, long *counts) {
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];
        long c = 0;
        // Standard popcount loop: clear lowest set bit until x == 0
        while (x) {
            x &= (x - 1);
            c++;
        }
        counts[i] = c;
    }
}
