void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /*
     * A^T is unit upper triangular. Output row i therefore depends only
     * on input rows i through m-1 of B. Processing rows in increasing
     * order ensures that every row k > i is still unmodified when used.
     */
    for (long i = 0; i < m; ++i) {
        double *bi = B + i * n;

        /* bi initially contains the diagonal contribution: 1 * B[i, :]. */
        for (long k = i + 1; k < m; ++k) {
            const double a = A[k * m + i];  /* A[k, i], k > i */
            const double *bk = B + k * n;

            for (long j = 0; j < n; ++j) {
                bi[j] += a * bk[j];
            }
        }

        for (long j = 0; j < n; ++j) {
            bi[j] *= alpha;
        }
    }
}
