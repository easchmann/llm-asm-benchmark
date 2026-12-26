/*
 * sort8: sort every consecutive block of 8 longs in ascending order.
 *
 * Each block is sorted with an optimal 19-comparator sorting network
 * for 8 elements (valid by the 0-1 principle for any totally ordered
 * values, including signed 64-bit integers).
 *
 * C11, no inline assembly, no SIMD intrinsics, no library includes.
 */

void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        long *p = a + base;

        /* Compare-exchange: after CE(i, j), p[i] <= p[j].
         * Written branchlessly so gcc can emit cmov instructions. */
#define CE(i, j)                                \
        do {                                    \
            long x_ = p[(i)];                   \
            long y_ = p[(j)];                   \
            long lo_ = x_ < y_ ? x_ : y_;       \
            long hi_ = x_ < y_ ? y_ : x_;       \
            p[(i)] = lo_;                       \
            p[(j)] = hi_;                       \
        } while (0)

        CE(0, 1); CE(2, 3); CE(4, 5); CE(6, 7);
        CE(0, 2); CE(1, 3); CE(4, 6); CE(5, 7);
        CE(1, 2); CE(5, 6); CE(0, 4); CE(3, 7);
        CE(1, 5); CE(2, 6);
        CE(1, 4); CE(3, 6);
        CE(2, 4); CE(3, 5);
        CE(3, 4);

#undef CE
    }
}
