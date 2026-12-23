void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    const double *a_row = A;
    const double *b_row = B;

    for (long i = 0; i < n; ++i) {
        double sum_a = 0.0;
        double sum_b = 0.0;

        for (long j = 0; j < n; ++j) {
            const double xj = x[j];
            sum_a += a_row[j] * xj;
            sum_b += b_row[j] * xj;
        }

        tmp[i] = sum_a;
        y[i] = alpha * sum_a + beta * sum_b;

        a_row += n;
        b_row += n;
    }
}
