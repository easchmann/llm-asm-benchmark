/* popcount.c
 *
 * Element-wise population count of an array of 64-bit words: one count per
 * element, stored as a long.
 *
 * Plain C11: no headers, no inline assembly, no compiler intrinsics.
 *
 * The counting core is the branch-free SWAR ("divide and conquer") algorithm.
 * Each step doubles both the width of the lane and the number of bits kept per
 * lane, so after three steps every byte of the word holds the number of set
 * bits of that byte (0..8).  The eight byte counts (total at most 64) are then
 * folded into the most significant byte with a multiplication by
 * 0x0101010101010101.
 *
 * The masks are written in a form that is valid for any word size, so the code
 * is portable as well (it happens to specialise to 0x55.., 0x33.., 0x0F..,
 * 0x01.. on the 64-bit unsigned long of x86-64 Linux).
 */

#define MASK2  (~0UL / 3UL)     /* 0x5555555555555555 */
#define MASK4  (~0UL / 5UL)     /* 0x3333333333333333 */
#define ONES   (~0UL / 255UL)   /* 0x0101010101010101 */
#define MASK8  (ONES * 15UL)    /* 0x0F0F0F0F0F0F0F0F */

static inline unsigned long popcount64(unsigned long x)
{
    x = x - ((x >> 1) & MASK2);                 /* bits per 2-bit lane  0..2 */
    x = (x & MASK4) + ((x >> 2) & MASK4);       /* bits per 4-bit lane  0..4 */
    x = (x + (x >> 4)) & MASK8;                 /* bits per byte        0..8 */

    /* Add the eight byte counts into the most significant byte. */
    return (x * ONES) >> (sizeof(x) * 8 - 8);
}

void popcount(long n, const unsigned long *a, long *counts)
{
    const unsigned long * restrict ap = a;
    long * restrict cp = counts;
    long i = 0;

    /* Main loop: four words at a time.  The four counting chains are
       independent, so loads, arithmetic and stores overlap well; `restrict`
       tells the compiler that a[] and counts[] do not alias. */
    for (; i + 4 <= n; i += 4) {
        unsigned long v0 = ap[i + 0];
        unsigned long v1 = ap[i + 1];
        unsigned long v2 = ap[i + 2];
        unsigned long v3 = ap[i + 3];

        cp[i + 0] = (long)popcount64(v0);
        cp[i + 1] = (long)popcount64(v1);
        cp[i + 2] = (long)popcount64(v2);
        cp[i + 3] = (long)popcount64(v3);
    }

    /* Remaining (at most three) elements. */
    for (; i < n; i++) {
        cp[i] = (long)popcount64(ap[i]);
    }
}
