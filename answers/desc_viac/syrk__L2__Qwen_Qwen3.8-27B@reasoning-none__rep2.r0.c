void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; i++) {
        for (long j = 0; j <= i; j++) {
            double sum = 0.0;
            for (long k = 0; k < m; k++) {
                sum += A[i * m + k] * A[j * m + k];
            }
            double new_val = alpha * sum;
            if (beta != 0.0) {
                new_val += beta * C[i * n + j];
            }
            C[i * n + j] = new_val;
        }
    }
}
