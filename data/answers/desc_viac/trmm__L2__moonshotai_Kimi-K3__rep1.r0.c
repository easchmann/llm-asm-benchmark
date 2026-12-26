/*
 * trmm: B = alpha * A^T * B
 *
 * A is an m x m unit lower triangular matrix (diagonal implicitly 1,
 * only entries A[k*m + i] with k > i are used), stored row-major.
 * B is an m x n row-major matrix, overwritten with the result.
 *
 * Since A^T is unit upper triangular, row i of the product is:
 *     (A^T B)(i, :) = B(i, :) + sum_{k=i+1}^{m-1} A(k, i) * B(k, :)
 * Row i depends only on rows k >= i of the original B, so processing
 * i from m-1 down to 0 makes the in-place update safe.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = m - 1; i >= 0; --i) {
        double *bi = B + i * n;

        /* Accumulate contributions from rows k > i (still unmodified),
         * starting from bi's own original values (unit diagonal). */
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
