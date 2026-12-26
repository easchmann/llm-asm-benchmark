void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; ++i) {
        const double *a_row = A + i * n;
        const double *b_row = B + i * n;
        double a_sum = 0.0;
        double b_sum = 0.0;

        for (long j = 0; j < n; ++j) {
            const double x_j = x[j];
            a_sum += a_row[j] * x_j;
            b_sum += b_row[j] * x_j;
        }

        tmp[i] = a_sum;
        y[i] = alpha * a_sum + beta * b_sum;
    }
}
