/*
 * sort8.c
 *
 * void sort8(long n, long *a);
 *
 * Sorts each consecutive group of 8 elements of a in ascending order, in
 * place.  n is a positive multiple of 8 and the elements are 64-bit signed
 * longs.
 *
 * The work for one group is done with the 19-comparator Batcher odd-even
 * merge sorting network for 8 inputs:
 *
 *     [ Batch bitonic halves ]                [ odd-even merge ]
 *     (0,1)(2,3)(0,2)(1,3)(1,2)               (0,4)(2,6)(2,4)
 *     (4,5)(6,7)(4,6)(5,7)(5,6)               (1,5)(3,7)(3,5)
 *                                             (1,2)(3,4)(5,6)
 *
 * Each group is loaded into eight local variables (so the whole computation
 * runs in registers) and stored back afterwards.
 */

#define CSWAP(i, j)                       \
    do {                                  \
        long ai = x##i, aj = x##j;        \
        long lo = ai < aj ? ai : aj;      \
        long hi = ai < aj ? aj : ai;      \
        x##i = lo;                        \
        x##j = hi;                        \
    } while (0)

void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        long x0 = a[base + 0];
        long x1 = a[base + 1];
        long x2 = a[base + 2];
        long x3 = a[base + 3];
        long x4 = a[base + 4];
        long x5 = a[base + 5];
        long x6 = a[base + 6];
        long x7 = a[base + 7];

        /* sort the low half  x0..x3 */
        CSWAP(0, 1);
        CSWAP(2, 3);
        CSWAP(0, 2);
        CSWAP(1, 3);
        CSWAP(1, 2);

        /* sort the high half x4..x7 */
        CSWAP(4, 5);
        CSWAP(6, 7);
        CSWAP(4, 6);
        CSWAP(5, 7);
        CSWAP(5, 6);

        /* odd-even merge, even subsequence */
        CSWAP(0, 4);
        CSWAP(2, 6);
        CSWAP(2, 4);

        /* odd-even merge, odd subsequence */
        CSWAP(1, 5);
        CSWAP(3, 7);
        CSWAP(3, 5);

        /* odd-even merge, final layer */
        CSWAP(1, 2);
        CSWAP(3, 4);
        CSWAP(5, 6);

        a[base + 0] = x0;
        a[base + 1] = x1;
        a[base + 2] = x2;
        a[base + 3] = x3;
        a[base + 4] = x4;
        a[base + 5] = x5;
        a[base + 6] = x6;
        a[base + 7] = x7;
    }
}

#undef CSWAP
