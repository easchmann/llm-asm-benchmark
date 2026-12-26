void gemver(long n, double alpha, double beta, double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* Start x with its non-matrix terms. */
    for (j = 0; j < n; ++j)
        x[j] += z[j];

    /*
     * Update A and accumulate beta*A^T*y in the same row-wise pass.
     * After all rows have been processed, x contains its final value.
     */
    for (i = 0; i < n; ++i) {
        double *row = A + i * n;
        const double u1i = u1[i];
        const double u2i = u2[i];
        const double beta_yi = beta * y[i];

        for (j = 0; j < n; ++j) {
            const double a = row[j] + u1i * v1[j] + u2i * v2[j];
            row[j] = a;
            x[j] += beta_yi * a;
        }
    }

    /* w = w + alpha*A*x, using the updated A and x. */
    for (i = 0; i < n; ++i) {
        const double *row = A + i * n;
        double sum = 0.0;

        for (j = 0; j < n; ++j)
            sum += row[j] * x[j];

        w[i] += alpha * sum;
    }
}
