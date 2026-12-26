/*
 * sort8: independently sort each consecutive block of 8 longs in
 * ascending order, in place.
 *
 * Each block is sorted with the optimal 19-comparator sorting network
 * for 8 inputs (depth 6).  Compare-exchange steps are written in a
 * branch-free style so gcc can emit conditional moves.
 */

void sort8(long n, long *a)
{
    for (long g = 0; g < n; g += 8) {
        long *p = a + g;

#define CE(i, j)                      \
        do {                          \
            long x_ = p[i];           \
            long y_ = p[j];           \
            p[i] = x_ < y_ ? x_ : y_; \
            p[j] = x_ < y_ ? y_ : x_; \
        } while (0)

        CE(0, 2); CE(1, 3); CE(4, 6); CE(5, 7);
        CE(0, 4); CE(1, 5); CE(2, 6); CE(3, 7);
        CE(0, 1); CE(2, 3); CE(4, 5); CE(6, 7);
        CE(2, 4); CE(3, 5);
        CE(1, 4); CE(3, 6);
        CE(1, 2); CE(3, 4); CE(5, 6);

#undef CE
    }
}
