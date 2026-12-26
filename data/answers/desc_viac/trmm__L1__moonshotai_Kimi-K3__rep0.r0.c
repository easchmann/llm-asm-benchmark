/*
 * trmm - unit lower triangular matrix-matrix multiply.
 *
 * For each row i of B (in increasing order):
 *     B[i][j] <- alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * A is m x m, unit lower triangular (diagonal implicitly 1, only the
 * strictly lower part is referenced).  B is m x n and is overwritten.
 * Both matrices are stored row-major.
 *
 * Because rows are processed in increasing order and row i's update only
 * reads rows k > i (which have not been modified yet), the operation can
 * be performed in place.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; ++i) {
        double *bi = B + i * n;

        /* Accumulate the contributions from the rows below i. */
        for (long k = i + 1; k < m; ++k) {
            const double a = A[k * m + i];
            const double *bk = B + k * n;
            for (long j = 0; j < n; ++j)
                bi[j] += a * bk[j];
        }

        /* Scale the completed row by alpha. */
        for (long j = 0; j < n; ++j)
            bi[j] *= alpha;
    }
}
