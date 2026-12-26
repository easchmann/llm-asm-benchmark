void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* Initialize y to zero */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }

    /* For each row i of A */
    for (i = 0; i < m; i++) {
        /* Compute tmp[i] = sum_j A[i,j] * x[j] */
        double s = 0.0;
        for (j = 0; j < n; j++) {
            s += A[i * n + j] * x[j];
        }
        tmp[i] = s;

        /* Add A[:,i] * tmp[i] to y: y[j] += A[i,j] * tmp[i] */
        for (j = 0; j < n; j++) {
            y[j] += A[i * n + j] * tmp[i];
        }
    }
}
