/*
 * sort8 - sort every group of 8 consecutive elements of an array
 *
 *   void sort8(long n, long *a);
 *
 * a holds n elements of type long, n is a positive multiple of 8.
 * For every group g of 8 consecutive elements a[8g] .. a[8g+7] the eight
 * elements are rearranged into ascending order, in place.
 *
 * Implementation: Batcher's odd-even merge sorting network specialised to
 * 8 inputs.  The 8 elements of a group are copied into local variables,
 * processed by 19 fixed compare-exchange steps and written back.  Every
 * compare-exchange is expressed with conditional expressions only, so the
 * machine code is branch free (gcc emits cmovs) and the running time does
 * not depend on the data.
 *
 * Compile with: gcc -std=c11 -O2
 *
 * Plain C11, no external headers.
 */

/* CE(x, y): order two elements, afterwards x <= y.
 * x and y must denote two distinct lvalues (the eight locals below). */
#define CE(x, y)                                    \
    do {                                            \
        long s8u_ = (x), s8v_ = (y);                \
        (x) = (s8u_ < s8v_) ? s8u_ : s8v_;          \
        (y) = (s8u_ < s8v_) ? s8v_ : s8u_;          \
    } while (0)

static void sort8_group(long *p)
{
    long x0 = p[0], x1 = p[1], x2 = p[2], x3 = p[3];
    long x4 = p[4], x5 = p[5], x6 = p[6], x7 = p[7];

    /* Sort the first four elements (odd-even mergesort on x0..x3). */
    CE(x0, x1);
    CE(x2, x3);
    CE(x0, x2);
    CE(x1, x3);
    CE(x1, x2);

    /* Sort the last four elements (odd-even mergesort on x4..x7). */
    CE(x4, x5);
    CE(x6, x7);
    CE(x4, x6);
    CE(x5, x7);
    CE(x5, x6);

    /* Odd-even merge of the two sorted halves (x0..x3) and (x4..x7):
     * first the sub-merge of the odd positions (x0,x2) with (x4,x6),
     * then the sub-merge of the even positions (x1,x3) with (x5,x7),
     * then the final interchanging comparators. */
    CE(x0, x4);
    CE(x2, x6);
    CE(x2, x4);

    CE(x1, x5);
    CE(x3, x7);
    CE(x3, x5);

    CE(x1, x2);
    CE(x3, x4);
    CE(x5, x6);

    p[0] = x0;  p[1] = x1;  p[2] = x2;  p[3] = x3;
    p[4] = x4;  p[5] = x5;  p[6] = x6;  p[7] = x7;
}

void sort8(long n, long *a)
{
    long i;

    for (i = 0; i < n; i += 8)
        sort8_group(a + i);
}
