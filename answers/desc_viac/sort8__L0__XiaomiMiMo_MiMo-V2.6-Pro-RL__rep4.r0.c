/*
 * sort8.c
 *
 * In-place sorting of every block of 8 consecutive 64-bit signed words.
 *
 * The function runs the 19-comparator optimal sorting network for 8 inputs
 * on each block of 8 elements of a.  n is a positive multiple of 8.  Each
 * comparator (i,j) means "put min(v[i],v[j]) into v[i] and max(v[i],v[j])
 * into v[j]".
 *
 * Comparator order:
 *    0,1   2,3   4,5   6,7   0,2   1,3   4,6   5,7
 *    1,2   5,6   0,4   3,7   1,5   2,6   1,4   3,6
 *    2,4   3,5   3,4
 *
 * By the 0-1 principle this network sorts every possible input, so each
 * block of 8 words ends up ascending (signed order).
 *
 * Implementation notes
 * --------------------
 * Each block is loaded into eight local variables, the 19 comparators are
 * statically unrolled and applied to those registers, and the block is
 * stored back.  The comparators are branch free:
 *
 *     d     = (x ^ y) & -(x < y)          (0, or x^y, or 0 for ties)
 *     min   =  y ^ d                       -> min(x,y)
 *     max   =  x ^ d                       -> max(x,y)
 *
 * so no data dependent control flow is emitted; the compiler just needs to
 * keep the eight words in registers.
 */

/*
 * Branch-free min/max swap of two long lvalues.
 */
#define S8_SORT2(u, v)                                                    \
    do {                                                                  \
        long s8_x_ = (u), s8_y_ = (v);                                    \
        long s8_d_ = (s8_x_ ^ s8_y_) & -(long)(s8_x_ < s8_y_);            \
        (u) = s8_y_ ^ s8_d_;                                              \
        (v) = s8_x_ ^ s8_d_;                                              \
    } while (0)

void sort8(long n, long *a)
{
    long g;

    for (g = 0; g < n; g += 8) {
        long *v = a + g;

        long x0 = v[0], x1 = v[1], x2 = v[2], x3 = v[3];
        long x4 = v[4], x5 = v[5], x6 = v[6], x7 = v[7];

        /* the 19 comparators of the network, in order */
        S8_SORT2(x0, x1);
        S8_SORT2(x2, x3);
        S8_SORT2(x4, x5);
        S8_SORT2(x6, x7);

        S8_SORT2(x0, x2);
        S8_SORT2(x1, x3);
        S8_SORT2(x4, x6);
        S8_SORT2(x5, x7);

        S8_SORT2(x1, x2);
        S8_SORT2(x5, x6);
        S8_SORT2(x0, x4);
        S8_SORT2(x3, x7);

        S8_SORT2(x1, x5);
        S8_SORT2(x2, x6);
        S8_SORT2(x1, x4);
        S8_SORT2(x3, x6);

        S8_SORT2(x2, x4);
        S8_SORT2(x3, x5);
        S8_SORT2(x3, x4);

        v[0] = x0;
        v[1] = x1;
        v[2] = x2;
        v[3] = x3;
        v[4] = x4;
        v[5] = x5;
        v[6] = x6;
        v[7] = x7;
    }
}

#undef S8_SORT2
