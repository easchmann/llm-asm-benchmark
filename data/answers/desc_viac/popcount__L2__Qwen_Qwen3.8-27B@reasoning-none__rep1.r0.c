#include <stdint.h>

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];
        int cnt = 0;
        for (int b = 0; b < 64; b++) {
            cnt += (int)(x & 1UL);
            x >>= 1;
        }
        counts[i] = cnt;
    }
}
