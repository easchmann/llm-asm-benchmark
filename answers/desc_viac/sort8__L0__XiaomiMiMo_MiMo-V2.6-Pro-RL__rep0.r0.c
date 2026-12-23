/*
 * sort8.c
 *
 * void sort8(long n, long *a);
 *
 * `a` holds `n` elements of type long (64-bit signed); `n` is a positive
 * multiple of 8.  The array is sorted in place: every group of 8 consecutive
 * elements a[g .. g+7] is put in ascending order independently of the other
 * groups.
 *
 * Each group is sorted with a 19-comparator sorting network (the minimal
 * network for 8 inputs), the comparators being applied in exactly the order
 * of the specification's NET table:
 *
 *     (0,1) (2,3) (4,5) (6,7)                       -- sort pairs
 *     (0,2) (1,3) (4,6) (5,7)                       -- 2-in merging
 *     (1,2) (5,6)                                   -- 4-in merge
 *     (0,4) (3,7) (1,5) (2,6)                       -- 8-in merge, step 1
 *     (1,4) (3,6)                                   -- step 2
 *     (2,4) (3,5)                                   -- step 3
 *     (3,4)                                         -- step 4
 *
 * A comparator (i,j) performs a compare-exchange that leaves x[i] <= x[j],
 * swapping only when x[i] is strictly greater than x[j].  Consequently the
 * produced array is identical to the one produced by the reference code,
 * including the relative order of equal elements.
 *
 * The eight values of the current block are kept in local variables
 * (registers) for the duration of the network, so the block is loaded once
 * and stored once around 19 cheap register-register compare-exchanges.
 *
 * Plain C11, no external dependencies, no inline assembly, no intrinsics.
 */

/* One comparator of the network: makes x_i <= x_j. */
#define S8_CMP(i, j)                    \
    do {                                \
        long lo_ = x##i;                \
        long hi_ = x##j;                \
        if (lo_ > hi_) {                \
            x##i = hi_;                 \
            x##j = lo_;                 \
        }                               \
    } while (0)

void sort8(long n, long *a)
{
    for (long g = 0; g + 8 <= n; g += 8) {
        long *v = a + g;

        /* Load the whole block into temporaries. */
        long x0 = v[0], x1 = v[1], x2 = v[2], x3 = v[3];
        long x4 = v[4], x5 = v[5], x6 = v[6], x7 = v[7];

        /* The 19 comparators, in the order of NET[][]. */
        S8_CMP(0, 1); S8_CMP(2, 3); S8_CMP(4, 5); S8_CMP(6, 7);
        S8_CMP(0, 2); S8_CMP(1, 3); S8_CMP(4, 6); S8_CMP(5, 7);
        S8_CMP(1, 2); S8_CMP(5, 6);
        S8_CMP(0, 4); S8_CMP(3, 7); S8_CMP(1, 5); S8_CMP(2, 6);
        S8_CMP(1, 4); S8_CMP(3, 6);
        S8_CMP(2, 4); S8_CMP(3, 5);
        S8_CMP(3, 4);

        /* Write the sorted block back. */
        v[0] = x0; v[1] = x1; v[2] = x2; v[3] = x3;
        v[4] = x4; v[5] = x5; v[6] = x6; v[7] = x7;
    }
}

#undef S8_CMP
