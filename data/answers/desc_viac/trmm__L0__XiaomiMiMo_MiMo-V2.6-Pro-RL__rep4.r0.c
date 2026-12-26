/*
 * trmm --  B := alpha * L^T * B
 *
 * A is an m x m row-major matrix whose strict lower triangle holds the unit lower
 * triangular factor L (the diagonal of L is 1, the entries of A above the diagonal
 * are never read).  B is the m x n row-major matrix, updated in place:
 *
 *     B[i*n + j] = alpha * ( B[i*n + j] +
 *                            sum_{k=i+1}^{m-1} A[k*m + i] * B[k*n + j] )
 *
 * Row k of B is only *read* as a source (rows k > i), so for every target row i the
 * source rows below it are still in their initial state; each row is written only
 * after all of its own contributions have been used.  The coefficients of an output
 * element are therefore accumulated with increasing k (the reduction order of the
 * definition) and alpha is applied only once the sum is complete, so the result is
 * identical to the reference triple loop.
 *
 * The work is tiled: a tile of B (IB rows by JB columns, <= 32 KiB) stays in cache
 * while the source rows below it are streamed through.  The innermost loop is a
 * contiguous update of a row segment (vectorisable), and the needed entries of A are
 * read contiguously from a single row of A.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const long ldA = m;   /* row-major leading dimensions */
    const long ldB = n;

    const long IB = 64;   /* target tile: 64 x 64 doubles = 32 KiB */
    const long JB = 64;

    for (long i0 = 0; i0 < m; i0 += IB) {
        long i1 = i0 + IB;
        if (i1 > m) i1 = m;

        for (long j0 = 0; j0 < n; j0 += JB) {
            long j1 = j0 + JB;
            if (j1 > n) j1 = n;
            const long jt = j1 - j0;

            /*
             * Source rows k = i0+1 .. m-1 in increasing order.  Row k has not been
             * touched yet when it is used (it is only overwritten later, in the tile
             * that contains k or in the scaling loop below), so it carries the
             * initial B values.  For a given k only the rows i < k of the tile are
             * updated, hence exactly the terms with k > i.
             */
            for (long k = i0 + 1; k < m; ++k) {
                const double * restrict src = B + k * ldB + j0;
                const double * restrict apk = A + k * ldA + i0;
                const long iend = (k < i1) ? k : i1;

                for (long i = i0; i < iend; ++i) {
                    const double a = apk[i - i0];
                    double * restrict dst = B + i * ldB + j0;
                    for (long j = 0; j < jt; ++j)
                        dst[j] += a * src[j];
                }
            }

            /* All contributions to the tile are done; apply alpha. */
            for (long i = i0; i < i1; ++i) {
                double * restrict dst = B + i * ldB + j0;
                for (long j = 0; j < jt; ++j)
                    dst[j] *= alpha;
            }
        }
    }
}
