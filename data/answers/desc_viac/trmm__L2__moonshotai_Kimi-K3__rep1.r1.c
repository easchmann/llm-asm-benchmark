/*
 * trmm: B = alpha * A^T * B  (in place)
 *
 * A is an m x m unit lower triangular matrix stored row-major:
 * the diagonal is implicitly 1 and only A[k*m + i] with k > i is used.
 * B is an m x n row-major matrix, overwritten with the result.
 *
 * A^T is unit upper triangular, so row i of the product is:
 *     (A^T B)(i, :) = B(i, :) + sum_{k=i+1}^{m-1} A(k, i) * B(k, :)
 *
 * Row i of the result depends only on rows k >= i of the *original* B.
 * Processing i upward (0, 1, ..., m-1) is therefore safe in place:
 * when row i is updated, every row k > i still holds its original
 * values, and rows updated later never read row i again.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; ++i) {
        double *bi = B + i * n;

        /* Accumulate contributions from rows k > i (still original),
         * starting from bi's own values (unit diagonal of A^T). */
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
