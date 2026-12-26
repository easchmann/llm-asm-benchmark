void trmv(long n, const double *L, const double *x, double *y)
{
    const double *row = L;

    for (long i = 0; i < n; ++i, row += n) {
        double sum = 0.0;
        for (long j = 0; j <= i; ++j) {
            sum += row[j] * x[j];
        }
        y[i] = sum;
    }
}
