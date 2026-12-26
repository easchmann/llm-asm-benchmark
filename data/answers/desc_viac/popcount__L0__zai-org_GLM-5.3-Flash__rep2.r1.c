#include <limits.h>

void popcount(long n, const unsigned long *a, long *counts)
{
    /* SWAR (SIMD-within-a-register) population count, plain C.
       On x86-64 Linux, unsigned long is 64-bit, so the masks below
       are the usual 0x5555..., 0x3333..., 0x0f0f..., 0x00ff...
       patterns, and the result ends up in the top byte. */
    const unsigned long w  = (unsigned long)sizeof(unsigned long) * CHAR_BIT;
    const unsigned long M1 = ~(0UL) / 3UL;   /* 0x5555...55 */
    const unsigned long M2 = ~(0UL) / 5UL;   /* 0x3333...33 */
    const unsigned long M4 = ~(0UL) / 17UL;  /* 0x0f0f...0f */
    const unsigned long M8 = ~(0UL) / 255UL; /* 0x0101...01 */
    /* shift by (w - w/8) = 56 for 64-bit types, so the final
       multiply-by-0x0101..01 leaves the total count in the top byte */
    const unsigned long shift = w - (w / 8);

    for (long i = 0; i < n; i++) {
        unsigned long v = a[i];

        v = v - ((v >> 1) & M1);          /* pairs     */
        v = (v & M2) + ((v >> 2) & M2);   /* nibbles   */
        v = (v + (v >> 4)) & M4;          /* bytes     */
        v = (v * M8) >> shift;            /* total, in top byte */

        counts[i] = (long)v;
    }
}
