void gesummv(long n, double alpha, double beta, const double *A,
             const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; ++i) {
        const double *a_row = A + i * n;
        const double *b_row = B + i * n;
        double ax = 0.0;
        double bx = 0.0;

        for (long j = 0; j < n; ++j) {
            ax += a_row[j] * x[j];
            bx += b_row[j] * x[j];
        }

        tmp[i] = ax;
        y[i] = alpha * ax + beta * bx;
    }
}
