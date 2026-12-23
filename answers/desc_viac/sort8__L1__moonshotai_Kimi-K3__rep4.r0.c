/*
 * sort8 - sort each group of 8 consecutive elements of a[] in ascending order.
 *
 * n is a positive multiple of 8.  The array is sorted in place, group by
 * group, using Batcher's odd-even merge sorting network for 8 elements
 * (19 compare-exchange operations, which is optimal).
 *
 * The compare-exchange is written branchlessly so that gcc lowers it to
 * conditional moves on x86-64.
 */

#define CS(x, y)                                  \
    do {                                          \
        long u_ = (x);                            \
        long v_ = (y);                            \
        (x) = (u_ < v_) ? u_ : v_;                \
        (y) = (u_ < v_) ? v_ : u_;                \
    } while (0)

void sort8(long n, long *a)
{
    for (long i = 0; i + 8 <= n; i += 8) {
        long *p = a + i;
        long a0 = p[0];
        long a1 = p[1];
        long a2 = p[2];
        long a3 = p[3];
        long a4 = p[4];
        long a5 = p[5];
        long a6 = p[6];
        long a7 = p[7];

        /* sort the two halves of 4 elements each */
        CS(a0, a1); CS(a2, a3); CS(a4, a5); CS(a6, a7);
        CS(a0, a2); CS(a1, a3); CS(a4, a6); CS(a5, a7);
        CS(a1, a2); CS(a5, a6);

        /* odd-even merge of the two sorted halves */
        CS(a0, a4); CS(a1, a5); CS(a2, a6); CS(a3, a7);
        CS(a2, a4); CS(a3, a5);
        CS(a1, a2); CS(a3, a4); CS(a5, a6);

        p[0] = a0;
        p[1] = a1;
        p[2] = a2;
        p[3] = a3;
        p[4] = a4;
        p[5] = a5;
        p[6] = a6;
        p[7] = a7;
    }
}
