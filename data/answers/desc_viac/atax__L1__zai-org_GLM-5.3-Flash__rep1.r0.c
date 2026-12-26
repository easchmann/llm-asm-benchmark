void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* Zero the output vector y. */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }

    for (i = 0; i < m; i++) {
        const double *row = A + i * n;

        /* tmp[i] = row i of A dotted with x. */
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += row[j] * x[j];
        }
        tmp[i] = sum;

        /* Update y with the contribution of row i. */
        for (j = 0; j < n; j++) {
            y[j] += row[j] * tmp[i];
        }
    }
}
