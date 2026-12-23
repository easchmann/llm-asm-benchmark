void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* set every element of y to 0 */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }

    for (i = 0; i < m; i++) {
        /* tmp[i] <- sum over j of A[i][j] * x[j] */
        double t = 0.0;
        for (j = 0; j < n; j++) {
            t += A[i * n + j] * x[j];
        }
        tmp[i] = t;

        /* for each column j of A: y[j] <- y[j] + A[i][j] * tmp[i] */
        for (j = 0; j < n; j++) {
            y[j] += A[i * n + j] * t;
        }
    }
}
