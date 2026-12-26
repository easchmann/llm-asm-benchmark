void trmm(long m, long n, double alpha, const double *A, double *B)
{
    if (alpha == 0.0) {
        for (long i = 0; i < m; ++i) {
            for (long j = 0; j < n; ++j) {
                B[i * n + j] = 0.0;
            }
        }
        return;
    }

    /*
     * Row i of A^T B is B[i] plus contributions from rows k > i.
     * Process rows in increasing i order so those source rows remain
     * unmodified until they are no longer needed.
     */
    for (long i = 0; i < m; ++i) {
        double *bi = B + i * n;

        for (long k = i + 1; k < m; ++k) {
            const double a = A[k * m + i];
            const double *bk = B + k * n;

            for (long j = 0; j < n; ++j) {
                bi[j] += a * bk[j];
            }
        }

        for (long j = 0; j < n; ++j) {
            bi[j] = alpha * bi[j];
        }
    }
}
