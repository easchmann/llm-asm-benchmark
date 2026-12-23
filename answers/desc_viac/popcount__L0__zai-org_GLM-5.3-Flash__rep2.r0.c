#include <limits.h>

void popcount(long n, const unsigned long *a, long *counts)
{
    /* SWAR (SIMD-within-a-register) population count for 64-bit values,
       implemented in plain C. Works for any width of unsigned long up to
       64 bits; the masks are built from the type's width. */
    const unsigned long w = (unsigned long)sizeof(unsigned long) * CHAR_BIT;
    const unsigned long M1 = ~(0UL) / 3UL;            /* 0x5555... */
    const unsigned long M2 = ~(0UL) / 5UL;            /* 0x3333... */
    const unsigned long M4 = ~(0UL) / 17UL;           /* 0x0f0f... */
    const unsigned long M8 = ~(0UL) / 255UL;          /* 0x00ff... */
    const unsigned long shift56 = w - (w / 8) - (w / 8) - (w / 8) - (w / 8)
                                  - (w / 8) - (w / 8) - (w / 8); /* w-7 for 64 bit */

    for (long i = 0; i < n; i++) {
        unsigned long v = a[i];

        v = v - ((v >> 1) & M1);
        if (w > 32) {
            v = (v & M2) + ((v >> 2) & M2);
            v = (v + (v >> 4)) & M4;
            v = (v * M8) >> shift56;
        } else {
            /* fallback for narrower unsigned long (not used on x86-64) */
            long c = 0;
            unsigned long t = v;
            while (t) {
                t &= t - 1;
                c++;
            }
            counts[i] = c;
            continue;
        }
        counts[i] = (long)v;
    }
}
