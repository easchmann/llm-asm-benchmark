/*
 * sort8 -- sort each consecutive group of 8 elements of a into
 * ascending order, in place.
 *
 * Each block of 8 is sorted with Batcher's odd-even mergesort
 * network (19 compare-exchanges, optimal for 8 inputs).  Using a
 * fixed comparison network avoids data-dependent branches inside
 * the block; the ternary-based compare-exchange compiles to
 * conditional moves on x86-64 with gcc.
 */

void sort8(long n, long *a)
{
#define CE(x, y) do {                       \
        long lo_ = (x) < (y) ? (x) : (y);   \
        long hi_ = (x) < (y) ? (y) : (x);   \
        (x) = lo_;                          \
        (y) = hi_;                          \
    } while (0)

    for (long k = 0; k < n; k += 8) {
        long *p = a + k;
        long a0 = p[0], a1 = p[1], a2 = p[2], a3 = p[3];
        long a4 = p[4], a5 = p[5], a6 = p[6], a7 = p[7];

        /* Stage 1: sort the four pairs */
        CE(a0, a1); CE(a2, a3); CE(a4, a5); CE(a6, a7);

        /* Stage 2: merge pairs into two sorted quadruples */
        CE(a0, a2); CE(a1, a3); CE(a1, a2);
        CE(a4, a6); CE(a5, a7); CE(a5, a6);

        /* Stage 3: merge the two sorted quadruples */
        CE(a0, a4); CE(a2, a6); CE(a2, a4);
        CE(a1, a5); CE(a3, a7); CE(a3, a5);
        CE(a1, a2); CE(a3, a4); CE(a5, a6);

        p[0] = a0; p[1] = a1; p[2] = a2; p[3] = a3;
        p[4] = a4; p[5] = a5; p[6] = a6; p[7] = a7;
    }

#undef CE
}
