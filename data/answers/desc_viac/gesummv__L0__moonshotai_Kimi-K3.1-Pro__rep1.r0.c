void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; ++i) {
        const double *a_row = A + i * n;
        const double *b_row = B + i * n;
        double t = 0.0;
        double yi = 0.0;

        for (long j = 0; j < n; ++j) {
            t = a_row[j] * x[j] + t;
            yi = b_row[j] * x[j] + yi;
        }

        tmp[i] = t;
        y[i] = alpha * t + beta * yi;
    }
}
