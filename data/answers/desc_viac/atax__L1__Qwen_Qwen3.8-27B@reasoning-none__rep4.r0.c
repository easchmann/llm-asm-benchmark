void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* Initialize y to zero */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }

    /* For each row i of A:
       tmp[i] = sum over j of A[i][j] * x[j]
       then for each column j: y[j] += A[i][j] * tmp[i] */
    for (i = 0; i < m; i++) {
        double tmp_val = 0.0;
        const double *row = A + i * n;

        /* Compute dot product of row i with x */
        for (j = 0; j < n; j++) {
            tmp_val += row[j] * x[j];
        }

        tmp[i] = tmp_val;

        /* Update y: y[j] += A[i][j] * tmp[i] */
        for (j = 0; j < n; j++) {
            y[j] += row[j] * tmp_val;
        }
    }
}
