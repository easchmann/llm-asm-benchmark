/*
 * trmm: B := alpha * A^T * B
 *
 * A is an m x m unit lower triangular matrix (row-major). Only the
 * entries below the diagonal are referenced; the diagonal is taken
 * to be 1 and the upper triangle is ignored.
 * B is an m x n matrix (row-major), overwritten with the result.
 *
 * A^T is unit upper triangular, so
 *     (A^T * B)(i,j) = B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j).
 *
 * Processing rows i in increasing order is safe for in-place
 * computation: row i of the result needs only rows k >= i of the
 * original B, and rows below i have not been modified yet.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; i++) {
        double *bi = B + i * n;

        /* Row i of A^T has entries A(k,i) for k > i (diagonal is 1). */
        for (long k = i + 1; k < m; k++) {
            const double a = A[k * m + i];
            const double *bk = B + k * n;

            for (long j = 0; j < n; j++)
                bi[j] += a * bk[j];
        }

        for (long j = 0; j < n; j++)
            bi[j] *= alpha;
    }
}
