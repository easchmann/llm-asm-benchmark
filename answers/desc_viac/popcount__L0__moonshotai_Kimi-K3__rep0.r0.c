/* popcount.c
 *
 * Count the number of set bits in each element of a[] and store the
 * results in counts[].  Uses a branch-free SWAR (SIMD within a register)
 * divide-and-conquer bit count; plain C11, no intrinsics or assembly.
 */

#define POP_M1  0x5555555555555555UL /* 01010101...  1-bit fields   */
#define POP_M2  0x3333333333333333UL /* 00110011...  2-bit fields   */
#define POP_M4  0x0F0F0F0F0F0F0F0FUL /* 00001111...  4-bit fields   */
#define POP_M8  0x00FF00FF00FF00FFUL /* 8-bit fields                */
#define POP_M16 0x0000FFFF0000FFFFUL /* 16-bit fields               */
#define POP_M32 0x00000000FFFFFFFFUL /* 32-bit fields               */

/* Population count of a single 64-bit word (result is 0..64). */
static long popcount64(unsigned long v)
{
    v = (v & POP_M1) + ((v >>  1) & POP_M1);   /* 32 x 2-bit sums  */
    v = (v & POP_M2) + ((v >>  2) & POP_M2);   /* 16 x 4-bit sums  */
    v = (v & POP_M4) + ((v >>  4) & POP_M4);   /* 8 x 8-bit sums   */
    v = (v & POP_M8) + ((v >>  8) & POP_M8);   /* 4 x 16-bit sums  */
    v = (v & POP_M16) + ((v >> 16) & POP_M16); /* 2 x 32-bit sums  */
    v = (v & POP_M32) + ((v >> 32) & POP_M32); /* total, 0..64     */
    return (long)v;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        counts[i] = popcount64(a[i]);
    }
}
