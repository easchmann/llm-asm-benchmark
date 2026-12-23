void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /* B <- alpha * A^T * B, with A unit lower triangular.
     *
     * Row i of A^T is (A[i][i]=1, A[i+1][i], ..., A[m-1][i]) padded
     * with zeros, so:
     *     (A^T B)[i][:] = B[i][:] + sum_{k=i+1}^{m-1} A[k][i] * B[k][:].
     *
     * Row i of the result only depends on rows k >= i of the original
     * B, so processing rows in increasing i order is safe in-place.
     */
    for (long i = 0; i < m; ++i) {
        double *Bi = B + i * n;

        for (long k = i + 1; k < m; ++k) {
            const double a = A[k * m + i];
            const double *Bk = B + k * n;
            for (long j = 0; j < n; ++j) {
                Bi[j] += a * Bk[j];
            }
        }

        for (long j = 0; j < n; ++j) {
            Bi[j] *= alpha;
        }
    }
}
