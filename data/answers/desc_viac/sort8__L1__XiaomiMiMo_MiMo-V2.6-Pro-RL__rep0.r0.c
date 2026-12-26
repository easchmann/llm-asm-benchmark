/*
 * sort8.c
 *
 * void sort8(long n, long *a);
 *
 * Sorts in place every block of 8 consecutive elements a[8g] .. a[8g+7]
 * into ascending order.  n is a positive multiple of 8; a holds n longs
 * (64-bit signed) in memory.
 *
 * Plain C11.  No headers, no inline assembly, no intrinsics.
 *
 * Each block is sorted with Batcher's odd-even mergesort expressed as a
 * hard-wired 19-comparator sorting network operating on values held in
 * registers (loads once, stores once).  Every compare-exchange is
 * branch-free (a pair of selects, typically two cmovs), so the cost per
 * block is completely data independent and there are no mispredictions.
 */

static inline void cx(long *pu, long *pv)
{
    long u = *pu;
    long v = *pv;

    /* Branch-free min/max pair. */
    long lo = (u < v) ? u : v;
    long hi = (u < v) ? v : u;

    *pu = lo;
    *pv = hi;
}

void sort8(long n, long *a)
{
    long *p;
    long *e;

    if (n <= 0) {
        return;
    }

    p = a;
    e = a + n;

    do {
        long x0 = p[0];
        long x1 = p[1];
        long x2 = p[2];
        long x3 = p[3];
        long x4 = p[4];
        long x5 = p[5];
        long x6 = p[6];
        long x7 = p[7];

        /* sort the first half [0..3] */
        cx(&x0, &x1);
        cx(&x2, &x3);
        cx(&x0, &x2);
        cx(&x1, &x3);
        cx(&x1, &x2);

        /* sort the second half [4..7] */
        cx(&x4, &x5);
        cx(&x6, &x7);
        cx(&x4, &x6);
        cx(&x5, &x7);
        cx(&x5, &x6);

        /* merge the two sorted halves:
         *  - merge the even streams {0,2} and {4,6} into 0,2,4,6 */
        cx(&x0, &x4);
        cx(&x2, &x6);
        cx(&x2, &x4);
        /*  - merge the odd streams {1,3} and {5,7} into 1,3,5,7 */
        cx(&x1, &x5);
        cx(&x3, &x7);
        cx(&x3, &x5);
        /*  - final fix-up of the two interleaved sorted streams */
        cx(&x1, &x2);
        cx(&x3, &x4);
        cx(&x5, &x6);

        p[0] = x0;
        p[1] = x1;
        p[2] = x2;
        p[3] = x3;
        p[4] = x4;
        p[5] = x5;
        p[6] = x6;
        p[7] = x7;

        p += 8;
    } while (p != e);
}
