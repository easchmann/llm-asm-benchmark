#include <stdint.h>

void popcount(long n, const unsigned long *a, long *counts) {
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];
        int count = 0;
        while (x) {
            x &= (x - 1);
            count++;
        }
        counts[i] = count;
    }
}
