/*
 * sort8: independently sort each block of 8 consecutive longs.
 *
 * Uses Batcher's odd-even mergesort sorting network for 8 elements
 * (19 compare-exchanges, optimal), applied to each group.
 */

void sort8(long n, long *a)
{
#define CE(i, j)                              \
    do {                                      \
        long xi_ = p[i];                      \
        long xj_ = p[j];                      \
        long lo_ = xi_ < xj_ ? xi_ : xj_;     \
        long hi_ = xi_ < xj_ ? xj_ : xi_;     \
        p[i] = lo_;                           \
        p[j] = hi_;                           \
    } while (0)

    for (long base = 0; base < n; base += 8) {
        long *p = a + base;

        /* Sort the two halves of 4 (and the pairs within them). */
        CE(0, 1); CE(2, 3); CE(4, 5); CE(6, 7);
        CE(0, 2); CE(1, 3); CE(4, 6); CE(5, 7);
        CE(1, 2); CE(5, 6);

        /* Odd-even merge of the two sorted halves. */
        CE(0, 4); CE(1, 5); CE(2, 6); CE(3, 7);
        CE(2, 4); CE(3, 5);
        CE(1, 2); CE(3, 4); CE(5, 6);
    }

#undef CE
}
