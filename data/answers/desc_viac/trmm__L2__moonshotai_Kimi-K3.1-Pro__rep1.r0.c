void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /*
     * Row i of the result is
     *
     *   alpha * (B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:]).
     *
     * Processing rows in increasing order ensures that every B[k,:]
     * read here still contains its original input value.
     */
    for (long i = 0; i < m; ++i) {
        double *out = B + i * n;

        for (long k = i + 1; k < m; ++k) {
            const double a = A[k * m + i];
            const double *row = B + k * n;

            for (long j = 0; j < n; ++j) {
                out[j] += a * row[j];
            }
        }

        for (long j = 0; j < n; ++j) {
            out[j] *= alpha;
        }
    }
}
