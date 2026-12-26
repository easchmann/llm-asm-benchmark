/*
 * lower_bound: batched binary search over a non-decreasing array.
 *
 * For each key keys[t], store in idx[t] the index of the first element
 * of sorted that is not less than keys[t] (i.e. the insertion position
 * that preserves order). The result is in the range [0, n].
 *
 * The count-based loop below is equivalent to the reference lo/hi
 * formulation and compiles to a branchless (cmov) inner loop with gcc
 * at -O2, which avoids branch-misprediction stalls for random keys.
 * The restrict qualifiers are valid because the arrays do not overlap.
 */
void lower_bound(long n, const long *restrict sorted,
                 long q, const long *restrict keys,
                 long *restrict idx)
{
    for (long t = 0; t < q; t++) {
        const long key = keys[t];
        long lo = 0;       /* start of the remaining candidate range */
        long len = n;      /* number of candidates left to inspect   */

        while (len > 0) {
            const long half = len >> 1;
            const long mid = lo + half;

            if (sorted[mid] < key) {
                /* sorted[mid] is too small: discard left half and mid */
                lo = mid + 1;
                len -= half + 1;
            } else {
                /* mid is a valid answer candidate: keep left half */
                len = half;
            }
        }

        idx[t] = lo;
    }
}
