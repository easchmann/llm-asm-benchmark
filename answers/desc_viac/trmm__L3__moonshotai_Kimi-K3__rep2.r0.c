void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const double *restrict a = A;
    double *restrict b = B;

    /* Process rows upward: row i may only be overwritten after it is no
       longer needed as an input for computing the rows below it. */
    for (long i = 0; i < m; ++i) {
        double *restrict bi = b + i * n;

        for (long k = i + 1; k < m; ++k) {
            const double a_ki = a[k * m + i];  /* Strict lower triangle */
            const double *restrict bk = b + k * n;

            for (long j = 0; j < n; ++j) {
                bi[j] += a_ki * bk[j];
            }
        }

        for (long j = 0; j < n; ++j) {
            bi[j] *= alpha;
        }
    }
}
