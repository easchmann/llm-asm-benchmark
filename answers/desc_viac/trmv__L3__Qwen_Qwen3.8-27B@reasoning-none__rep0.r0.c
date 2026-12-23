void trmv(long n, const double *L, const double *x, double *y)
{
    long i;
    long j;
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j <= i; j++) {
            sum += L[i * n + j] * x[j];
        }
        y[i] = sum;
    }
}
