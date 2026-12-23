/*
 * sort8.c
 *
 * void sort8(long n, long *a)
 *
 * Sorts a[] in place, block by block: for every 0 <= g < n/8 the eight
 * elements a[8g] .. a[8g+7] are put into ascending order independently
 * of the other blocks.  n is a positive multiple of 8 and the elements
 * are 64-bit signed longs (the target ABI's "long").
 *
 * A block is loaded into eight local scalars, sorted with an unrolled
 * Batcher odd-even merge network (19 compare-and-swaps, depth 6) and
 * stored back.  Plain C11 only: no inline assembly, no SIMD intrinsics,
 * no library calls, no #include needed.
 */

/*
 * CMP_SWAP(a, b): afterwards a <= b.
 * The arguments must be plain scalar objects (they get assigned to).
 * The repeated test folds into conditional moves, so this is branch
 * free; there is no load/store traffic because everything lives in
 * local scalars.
 */
#define CMP_SWAP(a, b)                             \
    do {                                           \
        long cmp_u_ = (a);                         \
        long cmp_v_ = (b);                         \
        (a) = (cmp_u_ < cmp_v_) ? cmp_u_ : cmp_v_; \
        (b) = (cmp_u_ < cmp_v_) ? cmp_v_ : cmp_u_; \
    } while (0)

/* Sort p[0] .. p[7] in place.  p must point at >= 8 elements. */
static inline void sort8_block(long *p)
{
    long x0 = p[0], x1 = p[1], x2 = p[2], x3 = p[3];
    long x4 = p[4], x5 = p[5], x6 = p[6], x7 = p[7];

    /* --- sort the low half x0..x3 (odd-even mergesort, 5 comparators) --- */
    CMP_SWAP(x0, x1);
    CMP_SWAP(x2, x3);
    CMP_SWAP(x0, x2);
    CMP_SWAP(x1, x3);
    CMP_SWAP(x1, x2);

    /* --- sort the high half x4..x7 (5 comparators) --- */
    CMP_SWAP(x4, x5);
    CMP_SWAP(x6, x7);
    CMP_SWAP(x4, x6);
    CMP_SWAP(x5, x7);
    CMP_SWAP(x5, x6);

    /*
     * --- odd-even merge of the two sorted halves (9 comparators) ---
     *
     * odd run:  x0 <= x2  merged with  x4 <= x6  ->  x0, x2, x4, x6
     * even run: x1 <= x3  merged with  x5 <= x7  ->  x1, x3, x5, x7
     * then the three final fixes on the interleaved pairs.
     */
    CMP_SWAP(x0, x4);
    CMP_SWAP(x2, x6);
    CMP_SWAP(x2, x4);

    CMP_SWAP(x1, x5);
    CMP_SWAP(x3, x7);
    CMP_SWAP(x3, x5);

    CMP_SWAP(x1, x2);
    CMP_SWAP(x3, x4);
    CMP_SWAP(x5, x6);

    p[0] = x0; p[1] = x1; p[2] = x2; p[3] = x3;
    p[4] = x4; p[5] = x5; p[6] = x6; p[7] = x7;
}

void sort8(long n, long *a)
{
    long i;
    for (i = 0; i < n; i += 8)
        sort8_block(a + i);
}
