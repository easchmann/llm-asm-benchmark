/* ---------------------------------------------------------------------------
 * sort8: sort every consecutive group of 8 elements of a into ascending order.
 *
 * Implementation note:
 *   Each block of 8 is loaded into local (register) variables, sorted with a
 *   fixed 19-comparator sorting network for 8 inputs (Batcher odd-even mergesort,
 *   which has the minimal known comparator count for n = 8), and written back.
 *   Only scalar long comparisons are used: no inline assembly, no SIMD
 *   intrinsics, no libc calls.  Duplicates, negative values and LONG_MIN are
 *   handled correctly because the comparator is a plain min/max pair.
 * ---------------------------------------------------------------------------
 */

void sort8(long n, long *a);

/* cmp_exch: put the smaller of the two values at *x and the larger at *y. */
static inline void cmp_exch(long *x, long *y)
{
    long u = *x;
    long v = *y;
    *x = (u < v) ? u : v;
    *y = (u < v) ? v : u;
}

void sort8(long n, long *a)
{
    long *p = a;
    long done;

    for (done = 0; done + 8 <= n; done += 8) {
        /* --- load one block of 8 into registers ------------------------- */
        long v0 = p[0], v1 = p[1], v2 = p[2], v3 = p[3];
        long v4 = p[4], v5 = p[5], v6 = p[6], v7 = p[7];

        /* --- sort the lower half v0..v3 -------------------------------- */
        cmp_exch(&v0, &v1);
        cmp_exch(&v2, &v3);
        cmp_exch(&v0, &v2);
        cmp_exch(&v1, &v3);
        cmp_exch(&v1, &v2);

        /* --- sort the upper half v4..v7 -------------------------------- */
        cmp_exch(&v4, &v5);
        cmp_exch(&v6, &v7);
        cmp_exch(&v4, &v6);
        cmp_exch(&v5, &v7);
        cmp_exch(&v5, &v6);

        /* --- merge the two sorted halves --------------------------------
         *     even subsequence: (0,4) (2,6) (2,4)
         *     odd  subsequence: (1,5) (3,7) (3,5)
         *     crossing steps  : (1,2) (3,4) (5,6)
         */
        cmp_exch(&v0, &v4);
        cmp_exch(&v2, &v6);
        cmp_exch(&v2, &v4);
        cmp_exch(&v1, &v5);
        cmp_exch(&v3, &v7);
        cmp_exch(&v3, &v5);
        cmp_exch(&v1, &v2);
        cmp_exch(&v3, &v4);
        cmp_exch(&v5, &v6);

        /* --- store the sorted block back ------------------------------- */
        p[0] = v0; p[1] = v1; p[2] = v2; p[3] = v3;
        p[4] = v4; p[5] = v5; p[6] = v6; p[7] = v7;

        p += 8;
    }

    /* Safety net: never reached when n is a multiple of 8 (as specified).
     * It keeps the routine from reading past the buffer if a caller ever
     * passes a non-multiple length: the partial trailing group is sorted
     * with a simple insertion sort. */
    if (done < n) {
        long *q = a + done;
        long len = n - done;
        long k, j;
        for (k = 1; k < len; ++k) {
            long t = q[k];
            j = k;
            while (j > 0 && q[j - 1] > t) {
                q[j] = q[j - 1];
                --j;
            }
            q[j] = t;
        }
    }
}
