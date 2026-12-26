void trmv(long n, const double *L, const double *x, double *y)
{
    long i, j;

    for (i = 0; i < n; i++) {
        const double *row = L + i * n;
        double sum = 0.0;
        for (j = 0; j <= i; j++) {
            sum += row[j] * x[j];
        }
        y[i] = sum;
    }
}
