/*
 * trmm: B = alpha * A^T * B
 *
 * A is m x m, unit lower triangular (diagonal implicitly 1, only the
 * strictly lower entries A[k*m + i] with k > i are used).
 * B is m x n, row-major, overwritten in place.
 *
 * Row i of the result is:
 *     B_new[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Row i only depends on original rows k >= i, so processing rows in
 * increasing order of i is safe in place: rows k > i are still unmodified
 * when row i is computed.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; ++i) {
        double *bi = B + i * n;

        /* Accumulate contributions from the strictly lower column of A. */
        for (long k = i + 1; k < m; ++k) {
            const double a = A[k * m + i];
            const double *bk = B + k * n;
            for (long j = 0; j < n; ++j)
                bi[j] += a * bk[j];
        }

        /* Apply the scalar factor alpha to the whole row. */
        for (long j = 0; j < n; ++j)
            bi[j] *= alpha;
    }
}
