void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j, k;

    /* First, scale the lower triangle of C by beta */
    for (i = 0; i < n; i++) {
        for (j = 0; j <= i; j++) {
            C[i * n + j] *= beta;
        }
    }

    /* Then, accumulate alpha * A * A^T into the lower triangle of C */
    for (i = 0; i < n; i++) {
        const double *Ai = &A[i * m];
        double *Ci = &C[i * n];

        for (j = 0; j <= i; j++) {
            const double *Aj = &A[j * m];
            double sum = 0.0;
            for (k = 0; k < m; k++) {
                sum += Ai[k] * Aj[k];
            }
            Ci[j] += alpha * sum;
        }
    }
}
