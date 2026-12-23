/*
 * trmm:  B := alpha * A^T * B
 *
 * A is m x m, unit lower triangular (row-major). Only entries A(k,i) with
 * k > i are used (the implied diagonal is 1). B is m x n (row-major) and is
 * overwritten in place.
 *
 * Since (A^T)(i,k) = A(k,i) is nonzero only for k >= i (with A(i,i) = 1),
 *
 *     B(i,j) = alpha * ( B(i,j) + sum_{k>i} A(k,i) * B(k,j) )
 *
 * Correctness note for in-place operation: row i's update must read the
 * ORIGINAL rows k > i. Therefore rows are processed in increasing i order;
 * row k is only overwritten (its own scaling/accumulation) after every
 * row i < k has consumed it.
 *
 * Blocking scheme (cache friendly, no stdlib, no intrinsics):
 *  - Columns of B are processed in blocks of TR_W so that a row-block of
 *    results (TR_IB rows x TR_W columns) fits comfortably in L2.
 *  - For each row block [i0, i1), the original values of those rows are
 *    saved in a small stack buffer. Then:
 *      phase 1: in-block contributions (k in (i, i1)) taken from the buffer,
 *      phase 2: contributions from all lower rows k >= i1 streamed once per
 *               block and fanned out over the TR_IB result rows (the streamed
 *               row then stays hot in L1 for the whole inner i loop),
 *      finally the result rows are scaled by alpha.
 *    Addition order per element matches the naive k-ascending reference
 *    summation.
 */

#define TR_IB 64   /* row-block size   */
#define TR_W  128  /* column-block size */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long j0, i0;

    /* BLAS semantics: alpha == 0 leaves B set to zero. */
    if (alpha == 0.0) {
        for (long i = 0; i < m; i++) {
            double *restrict Bi = B + i * n;
            for (long j = 0; j < n; j++) Bi[j] = 0.0;
        }
        return;
    }

    for (j0 = 0; j0 < n; j0 += TR_W) {
        long j1 = (j0 + TR_W < n) ? j0 + TR_W : n;
        long w  = j1 - j0;

        /* Staging buffer for the original values of one row block. */
        double orig[TR_IB * TR_W];

        for (i0 = 0; i0 < m; i0 += TR_IB) {
            long i1 = (i0 + TR_IB < m) ? i0 + TR_IB : m;
            long ib = i1 - i0;

            /* Save originals of rows [i0, i1) for the current column block. */
            for (long i = i0; i < i1; i++) {
                const double *restrict src = B + i * n + j0;
                double *restrict dst = orig + (i - i0) * TR_W;
                for (long j = 0; j < w; j++) dst[j] = src[j];
            }

            /* Phase 1: contributions from rows k inside the block, k > i.
             * The addends come from the saved originals, so rows of the
             * block may already carry partial results without harm.
             * Addition order for each row matches k ascending. */
            for (long kk = 0; kk < ib; kk++) {
                const double *restrict ok = orig + kk * TR_W;
                long kr = i0 + kk;
                for (long ii = 0; ii < kk; ii++) {
                    double a = A[kr * m + (i0 + ii)];   /* strictly below diag */
                    if (a == 0.0) continue;
                    double *restrict Bi = B + (i0 + ii) * n + j0;
                    for (long j = 0; j < w; j++) Bi[j] += a * ok[j];
                }
            }

            /* Phase 2: contributions from all rows k >= i1 (still original).
             * Stream each such row once; fan it out over the result rows,
             * which stay resident in cache during the k loop. */
            for (long k = i1; k < m; k++) {
                const double *restrict Bk = B + k * n + j0;
                for (long i = i0; i < i1; i++) {
                    double a = A[k * m + i];            /* strictly below diag */
                    if (a == 0.0) continue;
                    double *restrict Bi = B + i * n + j0;
                    for (long j = 0; j < w; j++) Bi[j] += a * Bk[j];
                }
            }

            /* Scale the finished result rows of this block. */
            for (long i = i0; i < i1; i++) {
                double *restrict Bi = B + i * n + j0;
                for (long j = 0; j < w; j++) Bi[j] *= alpha;
            }
        }
    }
}
