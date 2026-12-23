void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j, k;

    /* First, scale the lower triangle of C by beta */
    for (i = 0; i < n; i++) {
        for (j = 0; j <= i; j++) {
            C[i * n + j] *= beta;
        }
    }

    /* Then, add alpha * A * A^T to the lower triangle of C */
    /* C[i][j] += alpha * sum_k A[i][k] * A[j][k] */
    for (i = 0; i < n; i++) {
        for (j = 0; j <= i; j++) {
            double sum = 0.0;
            for (k = 0; k < m; k++) {
                sum += A[i * m + k] * A[j * m + k];
            }
            C[i * n + j] += alpha * sum;
        }
    }
}
