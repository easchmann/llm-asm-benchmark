/*
 * trmm: B = alpha * A^T * B
 *
 * A is m x m, unit lower triangular (diagonal implicitly 1, only the
 * strictly lower part A[k*m + i] with k > i is read; everything else is
 * ignored).  B is m x n, row-major, overwritten in place with the result.
 *
 * Since A^T is unit upper triangular, row i of the result is
 *     alpha * ( B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:] ).
 * Row i depends only on rows k >= i of the original B, so processing rows
 * in increasing order of i is safe for the in-place update: when row i is
 * computed, the rows below it (k > i) have not yet been touched.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; i++) {
        double *bi = B + i * n;

        /* bi <- alpha * bi  (contribution from the unit diagonal of A) */
        for (long j = 0; j < n; j++)
            bi[j] *= alpha;

        /* bi <- bi + alpha * A[k,i] * B[k,:]  for k > i */
        for (long k = i + 1; k < m; k++) {
            const double a = alpha * A[k * m + i];
            const double *bk = B + k * n;
            for (long j = 0; j < n; j++)
                bi[j] += a * bk[j];
        }
    }
}
