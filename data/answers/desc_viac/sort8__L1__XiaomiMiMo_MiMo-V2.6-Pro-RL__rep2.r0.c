/*
 * sort8.c
 *
 * void sort8(long n, long *a);
 *
 * `a` holds n 64-bit signed integers (n is a positive multiple of 8).  The
 * elements are treated as n/8 independent groups of eight; every group
 * a[8g] .. a[8g+7] is reordered in place into non-decreasing order.  Groups
 * do not interact with each other.
 *
 * Each group is sorted with Batcher's odd-even mergesort specialised to 8
 * inputs, i.e. with a 19-comparator sorting network acting on x0..x7:
 *
 *     (1) sort x0..x3 : (0,1) (2,3) (0,2) (1,3) (1,2)
 *     (2) sort x4..x7 : (4,5) (6,7) (4,6) (5,7) (5,6)
 *     (3) merge both  : (2,6) (0,4) (2,4) (3,7) (1,5) (3,5) (1,2) (3,4) (5,6)
 *
 * Every comparator is implemented as a branch-free min/max pair, so the
 * routine contains no data dependent control flow at all (no branches to be
 * mispredicted), the eight values stay in registers, and the compiler is free
 * to unroll/vectorise the group loop.
 */

#define S8_MINMAX(u, w)                                  \
    do {                                                 \
        const long s8_x = (u);                           \
        const long s8_y = (w);                           \
        (u) = s8_x < s8_y ? s8_x : s8_y;                 \
        (w) = s8_x < s8_y ? s8_y : s8_x;                 \
    } while (0)

void sort8(long n, long *a)
{
    long i;

    for (i = 0; i < n; i += 8) {
        /* load one group of eight */
        long x0 = a[i + 0];
        long x1 = a[i + 1];
        long x2 = a[i + 2];
        long x3 = a[i + 3];
        long x4 = a[i + 4];
        long x5 = a[i + 5];
        long x6 = a[i + 6];
        long x7 = a[i + 7];

        /* (1) sort the low half x0..x3 */
        S8_MINMAX(x0, x1);
        S8_MINMAX(x2, x3);
        S8_MINMAX(x0, x2);
        S8_MINMAX(x1, x3);
        S8_MINMAX(x1, x2);

        /* (2) sort the high half x4..x7 */
        S8_MINMAX(x4, x5);
        S8_MINMAX(x6, x7);
        S8_MINMAX(x4, x6);
        S8_MINMAX(x5, x7);
        S8_MINMAX(x5, x6);

        /* (3) merge the two sorted halves */
        S8_MINMAX(x2, x6);
        S8_MINMAX(x0, x4);
        S8_MINMAX(x2, x4);
        S8_MINMAX(x3, x7);
        S8_MINMAX(x1, x5);
        S8_MINMAX(x3, x5);
        S8_MINMAX(x1, x2);
        S8_MINMAX(x3, x4);
        S8_MINMAX(x5, x6);

        /* store the sorted group back */
        a[i + 0] = x0;
        a[i + 1] = x1;
        a[i + 2] = x2;
        a[i + 3] = x3;
        a[i + 4] = x4;
        a[i + 5] = x5;
        a[i + 6] = x6;
        a[i + 7] = x7;
    }
}

#undef S8_MINMAX
