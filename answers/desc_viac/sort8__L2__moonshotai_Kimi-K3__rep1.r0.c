/*
 * sort8: sort each consecutive block of 8 longs in ascending order, in place.
 *
 * Uses Batcher's odd-even mergesort network for 8 elements (19 comparators),
 * which is optimal in the number of comparisons.
 */

void sort8(long n, long *a)
{
    long g;

    for (g = 0; g < n; g += 8) {
        long *p = a + g;
        long t;

#define CS(i, j) do {                       \
            if (p[i] > p[j]) {              \
                t = p[i];                   \
                p[i] = p[j];                \
                p[j] = t;                   \
            }                               \
        } while (0)

        CS(0, 1); CS(2, 3); CS(4, 5); CS(6, 7);
        CS(0, 2); CS(1, 3); CS(4, 6); CS(5, 7);
        CS(1, 2); CS(5, 6);
        CS(0, 4); CS(1, 5); CS(2, 6); CS(3, 7);
        CS(2, 4); CS(3, 5);
        CS(1, 2); CS(3, 4); CS(5, 6);

#undef CS
    }
}
