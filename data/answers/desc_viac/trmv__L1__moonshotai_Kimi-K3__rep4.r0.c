void trmv(long n, const double *L, const double *x, double *y)
{
    const double *restrict Lr = L;
    const double *restrict xr = x;
    double *restrict yr = y;

    for (long i = 0; i < n; ++i) {
        const double *row = Lr + i * n;
        double sum = 0.0;
        for (long j = 0; j <= i; ++j) {
            sum += row[j] * xr[j];
        }
        yr[i] = sum;
    }
}
