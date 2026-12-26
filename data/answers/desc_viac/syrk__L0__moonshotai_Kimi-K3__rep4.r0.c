void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    double *restrict c = C;
    const double *restrict a = A;

    for (long i = 0; i < n; i++) {
        double *ci = c + i * n;
        const double *ai = a + i * m;

        /* Scale lower-triangular part of row i of C by beta. */
        for (long j = 0; j <= i; j++)
            ci[j] *= beta;

        /* Rank-m update: C(i,j) += alpha * A(i,k) * A(j,k) for j <= i. */
        for (long k = 0; k < m; k++) {
            double t = alpha * ai[k];
            const double *ak = a + k;   /* &A[0*m + k] */
            for (long j = 0; j <= i; j++)
                ci[j] += t * ak[j * m];
        }
    }
}
