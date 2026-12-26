#include <limits.h>

void popcount(long n, const unsigned long *a, long *counts)
{
#if ULONG_MAX == 0xFFFFFFFFFFFFFFFFUL
    const unsigned long m1 = 0x5555555555555555UL;
    const unsigned long m2 = 0x3333333333333333UL;
    const unsigned long m4 = 0x0f0f0f0f0f0f0f0fUL;
    const unsigned long h01 = 0x0101010101010101UL;

    for (long i = 0; i < n; i++) {
        unsigned long v = a[i];
        v = v - ((v >> 1) & m1);
        v = (v & m2) + ((v >> 2) & m2);
        v = (v + (v >> 4)) & m4;
        counts[i] = (long)((v * h01) >> 56);
    }
#else
    /* Portable fallback: one bit at a time, still O(n) per element */
    for (long i = 0; i < n; i++) {
        unsigned long v = a[i];
        long c = 0;
        while (v) {
            v &= v - 1;
            c++;
        }
        counts[i] = c;
    }
#endif
}
