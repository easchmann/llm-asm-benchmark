void gesummv(long n, double alpha, double beta,
             const double *A, const double *B, double *tmp,
             const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *a_row = A + i * n;
        const double *b_row = B + i * n;
        double tmp_sum = 0.0;
        double y_sum = 0.0;

        for (long j = 0; j < n; j++) {
            double xj = x[j];
            tmp_sum = a_row[j] * xj + tmp_sum;
            y_sum = b_row[j] * xj + y_sum;
        }

        tmp[i] = tmp_sum;
        y[i] = alpha * tmp_sum + beta * y_sum;
    }
}
