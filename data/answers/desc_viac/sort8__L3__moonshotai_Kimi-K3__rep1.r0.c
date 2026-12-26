/*
 * sort8: sort each consecutive group of 8 elements of a into ascending order.
 *
 * Each block of 8 is sorted with a Batcher odd-even mergesort sorting
 * network (19 compare-exchange steps), so no loops or recursion are
 * needed inside a block.
 */

#define CE(p, i, j)                                   \
    do {                                              \
        long ci_ = (p)[i], cj_ = (p)[j];              \
        if (cj_ < ci_) { (p)[i] = cj_; (p)[j] = ci_; } \
    } while (0)

static void sort8_block(long *p)
{
    /* Sort the four pairs. */
    CE(p, 0, 1); CE(p, 2, 3); CE(p, 4, 5); CE(p, 6, 7);

    /* Merge pairs into sorted groups of 4. */
    CE(p, 0, 2); CE(p, 1, 3); CE(p, 4, 6); CE(p, 5, 7);
    CE(p, 1, 2); CE(p, 5, 6);

    /* Merge the two sorted groups of 4. */
    CE(p, 0, 4); CE(p, 1, 5); CE(p, 2, 6); CE(p, 3, 7);
    CE(p, 2, 4); CE(p, 3, 5);
    CE(p, 1, 2); CE(p, 3, 4); CE(p, 5, 6);
}

void sort8(long n, long *a)
{
    long i;

    for (i = 0; i + 8 <= n; i += 8)
        sort8_block(a + i);
}
