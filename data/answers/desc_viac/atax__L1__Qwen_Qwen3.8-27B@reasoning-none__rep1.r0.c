void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* Zero out y */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }

    /* For each row i, compute tmp[i] = sum_j A[i][j] * x[j] */
    for (i = 0; i < m; i++) {
        double sum = 0.0;
        const double *Arow = A + i * n;
        for (j = 0; j < n; j++) {
            sum += Arow[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* For each row i and column j, y[j] += A[i][j] * tmp[i] */
    for (i = 0; i < m; i++) {
        const double *Arow = A + i * n;
        double ti = tmp[i];
        for (j = 0; j < n; j++) {
            y[j] += Arow[j] * ti;
        }
    }
}
