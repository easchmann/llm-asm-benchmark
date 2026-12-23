/*
 * trmm:  B <- alpha * L * B
 *
 * L is the m x m unit lower triangular matrix whose strictly lower
 * triangular part is stored in A (the diagonal is implicitly 1 and the
 * upper triangle of A is ignored).  Both A (m x m) and B (m x n) are
 * stored row-major.
 *
 * Row i of the result is
 *      B[i][:] <- alpha * ( B[i][:] + sum_{k=i+1}^{m-1} A[k][i] * B[k][:] )
 *
 * Rows are processed in increasing order; row i only reads rows k > i,
 * which have not been overwritten yet, so the computation is done
 * entirely in place.  Each inner loop walks one row of B contiguously,
 * and the scaling by alpha is folded into the first update of each row.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; ++i) {
        double *restrict bi = B + i * n;
        long k = i + 1;

        if (k < m) {
            /*
             * First contribution also applies the alpha scaling:
             *   bi <- alpha * bi + (alpha * A[k][i]) * B[k]
             */
            const double a0 = alpha * A[k * m + i];
            const double *restrict bk = B + k * n;
            for (long j = 0; j < n; ++j)
                bi[j] = alpha * bi[j] + a0 * bk[j];

            /* Contributions from the remaining rows below row i. */
            for (++k; k < m; ++k) {
                const double a = alpha * A[k * m + i];
                const double *restrict br = B + k * n;
                for (long j = 0; j < n; ++j)
                    bi[j] += a * br[j];
            }
        } else {
            /* Last row has no strictly lower contribution: just scale. */
            for (long j = 0; j < n; ++j)
                bi[j] *= alpha;
        }
    }
}
