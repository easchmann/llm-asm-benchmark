/* Plain C11 SWAR popcount for 64-bit values.
   Computes, for each i, the number of set bits in a[i] and stores it in counts[i]. */

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; i++) {
        unsigned long x = a[i];

        /*SWAR: count bits in a 64-bit word using parallel bit tricks.
          Treat unsigned long as 64-bit (unsigned long is 64-bit on
          x86-64 Linux). */
        x = x - ((x >> 1) & 0x5555555555555555UL);
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
        x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL;
        x = x + (x >> 8);
        x = x + (x >> 16);
        x = x + (x >> 32);

        counts[i] = (long)(x & 0x7fUL);
    }
}
