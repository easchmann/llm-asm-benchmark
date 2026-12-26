#include <math.h>

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        unsigned long v = a[i];

        /* Divide-and-conquer popcount (SWAR), 64-bit, no intrinsics. */
        v = v - ((v >> 1) & 0x5555555555555555UL);
        v = (v & 0x3333333333333333UL) + ((v >> 2) & 0x3333333333333333UL);
        v = (v + (v >> 4)) & 0x0f0f0f0f0f0f0f0fUL;
        v = v + (v >> 8);
        v = v + (v >> 16);
        v = v + (v >> 32);
        counts[i] = (long)(v & 0x7fUL);
    }
}
