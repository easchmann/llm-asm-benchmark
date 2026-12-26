/*
 * trmm: B := alpha * A^T * B
 *
 * A is an m x m unit lower triangular matrix (row-major). Only the
 * entries below the diagonal are used; the diagonal is implicitly 1.
 * B is an m x n matrix (row-major), overwritten in place.
 *
 * Result row i is:  alpha * ( B(i,:) + sum_{k=i+1}^{m-1} A(k,i) * B(k,:) )
 *
 * Because result row i depends only on original rows k >= i of B, rows
 * can be processed top-down while accumulating directly into row i:
 * rows k < i (already overwritten) are never read again, and row i is
 * never used as a source for itself beyond its original values.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; i++) {
        double *bi = B + i * n;

        for (long k = i + 1; k < m; k++) {
            const double a = A[k * m + i];
            const double *bk = B + k * n;

            for (long j = 0; j < n; j++) {
                bi[j] += a * bk[j];
            }
        }

        for (long j = 0; j < n; j++) {
            bi[j] *= alpha;
        }
    }
}
