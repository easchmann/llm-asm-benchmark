/*
 * sort8.c
 *
 * void sort8(long n, long *a);
 *
 * Sorts every block of 8 consecutive elements of a[] in ascending order,
 * in place.  n is assumed to be a positive multiple of 8 (the code stays
 * correct for any n >= 0).
 *
 * Each block is sorted with a 19-comparator Batcher odd-even merging
 * network used as a permutation of the eight loaded values:
 *
 *   fields 0..3 :  (0,1)(2,3)(0,2)(1,3)(1,2)        -- sort low half
 *   fields 4..7 :  (4,5)(6,7)(4,6)(5,7)(5,6)        -- sort high half
 *   merge       :  (0,4)(2,6)(2,4)                  -- even subsequence
 *                  (1,5)(3,7)(3,5)                  -- odd  subsequence
 *                  (1,2)(3,4)(5,6)                  -- interleave
 *
 * The eight values stay in local variables for the whole block, and every
 * comparison is a branchless min/max written as a ternary, so gcc emits
 * plain conditional moves on x86-64 (no inline assembly, no intrinsics).
 * No library header is needed.
 */

static inline long s8_min(long x, long y)
{
    return x < y ? x : y;
}

static inline long s8_max(long x, long y)
{
    return x < y ? y : x;
}

/* One comparator of the network: order (x,y) so that x <= y afterwards. */
#define S8_CMP_SWAP(x, y)                       \
    do {                                        \
        long s8_u_ = (x);                       \
        long s8_v_ = (y);                       \
        (x) = s8_min(s8_u_, s8_v_);             \
        (y) = s8_max(s8_u_, s8_v_);             \
    } while (0)

void sort8(long n, long *a)
{
    long base = 0;

    for (; base + 8 <= n; base += 8) {
        long *p = a + base;

        /* keep the whole block in registers */
        long x0 = p[0], x1 = p[1], x2 = p[2], x3 = p[3];
        long x4 = p[4], x5 = p[5], x6 = p[6], x7 = p[7];

        /* ---- sort the low half  x0..x3 ---- */
        S8_CMP_SWAP(x0, x1);
        S8_CMP_SWAP(x2, x3);
        S8_CMP_SWAP(x0, x2);
        S8_CMP_SWAP(x1, x3);
        S8_CMP_SWAP(x1, x2);

        /* ---- sort the high half x4..x7 ---- */
        S8_CMP_SWAP(x4, x5);
        S8_CMP_SWAP(x6, x7);
        S8_CMP_SWAP(x4, x6);
        S8_CMP_SWAP(x5, x7);
        S8_CMP_SWAP(x5, x6);

        /* ---- odd-even merge of the two sorted halves ---- */
        /* even subsequence (indices 0,2,4,6) */
        S8_CMP_SWAP(x0, x4);
        S8_CMP_SWAP(x2, x6);
        S8_CMP_SWAP(x2, x4);
        /* odd subsequence (indices 1,3,5,7) */
        S8_CMP_SWAP(x1, x5);
        S8_CMP_SWAP(x3, x7);
        S8_CMP_SWAP(x3, x5);
        /* interleave */
        S8_CMP_SWAP(x1, x2);
        S8_CMP_SWAP(x3, x4);
        S8_CMP_SWAP(x5, x6);

        p[0] = x0; p[1] = x1; p[2] = x2; p[3] = x3;
        p[4] = x4; p[5] = x5; p[6] = x6; p[7] = x7;
    }

    /*
     * n is a positive multiple of 8, so the code below never executes for
     * the specified usage.  It merely keeps the result sensible (the rest
     * sorted) if a caller passes a length that is not a multiple of 8.
     */
    for (long j = base + 1; j < n; ++j) {
        long v = a[j];
        long k = j;
        while (k > base && a[k - 1] > v) {
            a[k] = a[k - 1];
            --k;
        }
        a[k] = v;
    }
}
