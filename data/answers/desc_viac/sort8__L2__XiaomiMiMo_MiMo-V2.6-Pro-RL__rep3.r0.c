/*
 * sort8.c
 *
 * void sort8(long n, long *a);
 *
 * n is a positive multiple of 8 and a holds n 64-bit signed longs.
 * For every block a[8g .. 8g+7] the element order is permuted so that
 * a[8g] <= a[8g+1] <= ... <= a[8g+7].  The array is modified in place.
 *
 * Each block of eight is sorted with a fixed 19-comparator sorting
 * network (two 4-element sorters followed by Batcher's odd-even merge),
 * so every block costs the same small number of branch-free
 * compare-exchange operations irrespective of the data.
 *
 * Network layout (indices relative to the start of a block):
 *
 *   sort low  half : (0,1) (2,3) (0,2) (1,3) (1,2)
 *   sort high half : (4,5) (6,7) (4,6) (5,7) (5,6)
 *   merge odd pops : (0,4) (2,6) (2,4)
 *   merge even pops: (1,5) (3,7) (3,5)
 *   final cleanup  : (1,2) (3,4) (5,6)
 */

/* Compare-exchange: leave the smaller value in u and the larger in v. */
#define CE(u, v)                                    \
    do {                                            \
        long cu = (u);                              \
        long cv = (v);                              \
        (u) = (cv < cu) ? cv : cu;                  \
        (v) = (cv < cu) ? cu : cv;                  \
    } while (0)

void sort8(long n, long *a)
{
    long *const end = a + n;
    long *p;

    for (p = a; p < end; p += 8) {
        /* pull the block into registers */
        long x0 = p[0], x1 = p[1], x2 = p[2], x3 = p[3];
        long x4 = p[4], x5 = p[5], x6 = p[6], x7 = p[7];

        /* sort the low four */
        CE(x0, x1); CE(x2, x3); CE(x0, x2); CE(x1, x3); CE(x1, x2);

        /* sort the high four */
        CE(x4, x5); CE(x6, x7); CE(x4, x6); CE(x5, x7); CE(x5, x6);

        /* Batcher odd-even merge of the two sorted halves */
        CE(x0, x4); CE(x2, x6); CE(x2, x4);
        CE(x1, x5); CE(x3, x7); CE(x3, x5);
        CE(x1, x2); CE(x3, x4); CE(x5, x6);

        /* write the sorted block back */
        p[0] = x0; p[1] = x1; p[2] = x2; p[3] = x3;
        p[4] = x4; p[5] = x5; p[6] = x6; p[7] = x7;
    }
}

#undef CE
