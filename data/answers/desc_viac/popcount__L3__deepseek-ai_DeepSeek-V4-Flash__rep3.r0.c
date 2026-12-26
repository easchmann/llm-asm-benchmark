#include <math.h>

void popcount(long n, const unsigned long *a, long *counts) {
    for (long i = 0; i < n; i++) {
        // Use a popcount algorithm that works on a single 64-bit value.
        // We'll use a portable bit-counting method that avoids builtins.
        unsigned long v = a[i];
        unsigned long count;
        
        // This is a well-known SWAR (SIMD Within A Register) technique.
        // It counts bits in a 64-bit integer without using hardware popcount.
        // It works by repeatedly summing bits in parallel bit-fields.
        v = v - ((v >> 1) & 0x5555555555555555UL);
        v = (v & 0x3333333333333333UL) + ((v >> 2) & 0x3333333333333333UL);
        v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
        count = (v * 0x0101010101010101UL) >> 56;
        
        counts[i] = (long)count;
    }
}
