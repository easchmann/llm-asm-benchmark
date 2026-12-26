#include <math.h>

void popcount(long n, const unsigned long *a, long *counts) {
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];
        long cnt = 0;
        // Count bits using Brian Kernighan's algorithm (works for 64-bit values)
        while (x) {
            x &= (x - 1);
            cnt++;
        }
        counts[i] = cnt;
    }
}
