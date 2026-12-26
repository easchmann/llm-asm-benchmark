#include <math.h>

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        unsigned long val = a[i];
        long count = 0;
        for (int b = 0; b < 64; b++) {
            count += (val >> b) & 1UL;
        }
        counts[i] = count;
    }
}
