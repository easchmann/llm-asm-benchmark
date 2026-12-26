/*
 * sort8.c
 *
 * void sort8(long n, long *a);
 *
 * Sorts, in place, every block of 8 consecutive elements of a[0..n-1]:
 * for each 0 <= g < n/8 the segment a[8g..8g+7] is permuted so that
 * a[8g] <= a[8g+1] <= ... <= a[8g+7].  n is a run-time value (a positive
 * multiple of 8), the elements are 64-bit signed longs.
 *
 * Each block is sorted by the optimal 19-comparator sorting network for
 * eight inputs (Batcher's odd-even mergesort):
 *
 *     {0,1} {2,3} {4,5} {6,7}
 *     {0,2} {1,3} {4,6} {5,7}
 *     {1,2} {5,6}
 *     {0,4} {1,5} {2,6} {3,7}
 *     {2,4} {3,5}
 *     {1,2} {3,4} {5,6}
 *
 * where {i,j} writes min(x_i,x_j) into x_i and max(x_i,x_j) into x_j.
 * The eight values of a block live in local variables, and every
 * comparator is evaluated unconditionally (conditional move), so the
 * block code is straight-line and branch free.  All comparisons use
 * ordinary signed relational operators, so no overflow can occur.
 */

/* Compare-and-swap of the local variables x##i and x##j. */
#define SORT8_CS(i, j)                        \
    do {                                      \
        long u_ = x##i, v_ = x##j;            \
        x##i = (u_ < v_) ? u_ : v_;           \
        x##j = (u_ < v_) ? v_ : u_;           \
    } while (0)

void sort8(long n, long *a)
{
    long *p = a;

    /* One 19-comparator network per group of eight elements. */
    while (n >= 8) {
        long x0 = p[0], x1 = p[1], x2 = p[2], x3 = p[3];
        long x4 = p[4], x5 = p[5], x6 = p[6], x7 = p[7];

        /* sort the two half-groups of four */
        SORT8_CS(0, 1); SORT8_CS(2, 3); SORT8_CS(4, 5); SORT8_CS(6, 7);
        SORT8_CS(0, 2); SORT8_CS(1, 3); SORT8_CS(4, 6); SORT8_CS(5, 7);
        SORT8_CS(1, 2); SORT8_CS(5, 6);

        /* merge the two sorted halves */
        SORT8_CS(0, 4); SORT8_CS(1, 5); SORT8_CS(2, 6); SORT8_CS(3, 7);
        SORT8_CS(2, 4); SORT8_CS(3, 5);
        SORT8_CS(1, 2); SORT8_CS(3, 4); SORT8_CS(5, 6);

        p[0] = x0; p[1] = x1; p[2] = x2; p[3] = x3;
        p[4] = x4; p[5] = x5; p[6] = x6; p[7] = x7;

        p += 8;
        n -= 8;
    }

    /* Safety net: unreachable when n is a multiple of 8. */
    if (n > 1) {
        long i;
        for (i = 1; i < n; ++i) {
            long key = p[i];
            long j = i;
            while (j > 0 && p[j - 1] > key) {
                p[j] = p[j - 1];
                --j;
            }
            p[j] = key;
        }
    }
}

#undef SORT8_CS
