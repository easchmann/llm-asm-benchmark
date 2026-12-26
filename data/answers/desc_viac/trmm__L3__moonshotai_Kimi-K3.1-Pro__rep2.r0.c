void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /*
     * Row i of the result depends only on the original rows i through m-1
     * of B.  Processing rows in increasing order therefore permits in-place
     * computation: rows overwritten earlier are never needed again.
     */
    for (long i = 0; i < m; ++i) {
        double *bi = B + i * n;

        /* The unit diagonal contributes the original bi unchanged. */
        for (long k = i + 1; k < m; ++k) {
            const double aki = A[k * m + i];
            const double *bk = B + k * n;

            for (long j = 0; j < n; ++j) {
                bi[j] += aki * bk[j];
            }
        }

        for (long j = 0; j < n; ++j) {
            bi[j] *= alpha;
        }
    }
}
