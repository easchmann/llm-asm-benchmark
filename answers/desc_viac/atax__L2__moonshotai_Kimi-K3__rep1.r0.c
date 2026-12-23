void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* tmp = A * x */
    for (i = 0; i < m; i++) {
        const double *row = A + i * n;
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += row[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* y = 0 */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }

    /* y = A^T * tmp, accumulating row by row for cache-friendly access */
    for (i = 0; i < m; i++) {
        const double *row = A + i * n;
        double t = tmp[i];
        for (j = 0; j < n; j++) {
            y[j] += row[j] * t;
        }
    }
}
