void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /*
     * Row i of A^T B is B[i] plus the sum of A[k,i] * B[k]
     * for k > i.  Processing rows from top to bottom ensures that
     * every source row of B is used before it can be overwritten.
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
            bi[j] *= alpha;
        }
    }
}
