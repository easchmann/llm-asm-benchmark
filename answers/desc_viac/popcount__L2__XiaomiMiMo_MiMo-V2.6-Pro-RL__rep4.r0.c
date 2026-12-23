/* popcount.c
 *
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * counts[i] = number of set bits in a[i], 0 <= i < n.
 *
 * Implementation: classic branch-free SWAR (SIMD-within-a-register) bit
 * counting.  Only shifts, masks and adds are used, so the code is plain
 * C11 and portable, yet gcc (with -O2/-O3) emits a very tight loop --
 * on x86-64 it compiles to the POPCNT instruction when -mpopcnt/-march
 * is enabled, and otherwise to a handful of shifts/or.', no inline asm
 * or intrinsics are needed.
 */

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; ++i) {
        unsigned long x = a[i];
        unsigned long s;

        /* Within each 2-bit group: number of set bits, 0..2. */
        x = x - ((x >> 1) & 0x5555555555555555UL);

        /* Within each 4-bit group (nibble): 0..4. */
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

        /* Within each 8-bit group: kept in the low nibble of each byte,
           0..8 (the sums below can never overflow a byte or a nibble). */
        x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;

        /* Horizontally add the 8 bytes into the low byte: 0..64. */
        s = x + (x >> 8);          /* byte i holds c_i + c_{i+1}  */
        s = s + (s >> 16);         /* byte i holds c_i .. c_{i+3} */
        s = s + (s >> 32);         /* byte 0 holds the full sum    */

        counts[i] = (long)(s & 0xFFUL);
    }
}
