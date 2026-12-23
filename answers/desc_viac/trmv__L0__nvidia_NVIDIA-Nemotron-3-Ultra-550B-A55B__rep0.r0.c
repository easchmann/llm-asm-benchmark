void trmv(long n, const double *L, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        long row_offset = i * n;
        for (long j = 0; j <= i; j++) {
            sum += L[row_offset + j] * x[j];
        }
        y[i] = sum;
    }
}
