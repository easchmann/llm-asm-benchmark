/* call-id: 401076 */
/*
 * popcount: count the number of set bits in each element of `a`
 * and store the results in `counts`.
 *
 * Uses the classic SWAR (SIMD within a register) technique, which is
 * plain portable C and needs no intrinsics or inline assembly.
 * On x86-64 Linux, unsigned long is 64 bits (LP64), so the final
 * shift by 56 yields the total bit count of the 64-bit word.
 */
void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        unsigned long v = a[i];

        /* Sum adjacent bits: each 2-bit field holds the count of its bits. */
        v = v - ((v >> 1) & 0x5555555555555555UL);

        /* Sum adjacent 2-bit fields into 4-bit fields. */
        v = (v & 0x3333333333333333UL) + ((v >> 2) & 0x3333333333333333UL);

        /* Sum adjacent 4-bit fields into 8-bit fields (max 8, no overflow). */
        v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0FUL;

        /* Horizontal sum of all 8 bytes lands in the top byte. */
        v = (v * 0x0101010101010101UL) >> 56;

        counts[i] = (long)v;
    }
}
