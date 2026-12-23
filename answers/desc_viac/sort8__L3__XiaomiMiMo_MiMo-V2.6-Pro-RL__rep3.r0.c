/*
 * sort8.c
 *
 * void sort8(long n, long *a);
 *
 * n is a positive multiple of 8.  a points to n values of type long (64-bit
 * signed).  Each consecutive block of 8 values is sorted ascending, in place.
 *
 * Every block is sorted with a fixed, branchless 19-comparator sorting
 * network (Batcher's odd-even mergesort on 8 inputs).  Each compare/exchange
 * leaves the smaller value in the lower-indexed position, so after the
 * network v0 <= v1 <= ... <= v7 holds.  The block is held in local
 * variables for the duration of the network, so the memory array is read
 * once and written once per block.
 */

/* compare/exchange of two distinct lvalues: X gets the minimum, Y the maximum */
#define CE(X, Y)                                 \
    do {                                         \
        long ce_x_ = (X);                        \
        long ce_y_ = (Y);                        \
        (X) = (ce_x_ < ce_y_) ? ce_x_ : ce_y_;   \
        (Y) = (ce_x_ < ce_y_) ? ce_y_ : ce_x_;   \
    } while (0)

void sort8(long n, long *a)
{
    long base;

    for (base = 0; base < n; base += 8) {
        long *p = a + base;

        long v0 = p[0];
        long v1 = p[1];
        long v2 = p[2];
        long v3 = p[3];
        long v4 = p[4];
        long v5 = p[5];
        long v6 = p[6];
        long v7 = p[7];

        /* sort v0..v3 */
        CE(v0, v1);
        CE(v2, v3);
        CE(v0, v2);
        CE(v1, v3);
        CE(v1, v2);

        /* sort v4..v7 */
        CE(v4, v5);
        CE(v6, v7);
        CE(v4, v6);
        CE(v5, v7);
        CE(v5, v6);

        /* odd-even merge of the two sorted halves */
        CE(v0, v4);
        CE(v2, v6);
        CE(v2, v4);
        CE(v1, v5);
        CE(v3, v7);
        CE(v3, v5);
        CE(v1, v2);
        CE(v3, v4);
        CE(v5, v6);

        p[0] = v0;
        p[1] = v1;
        p[2] = v2;
        p[3] = v3;
        p[4] = v4;
        p[5] = v5;
        p[6] = v6;
        p[7] = v7;
    }
}
