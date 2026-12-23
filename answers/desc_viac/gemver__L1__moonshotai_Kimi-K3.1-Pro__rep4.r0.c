void gemver(long n, double alpha, double beta, double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A = A + u1*v1^T + u2*v2^T */
    for (i = 0; i < n; ++i) {
        double *row = A + i * n;
        const double u1i = u1[i];
        const double u2i = u2[i];

        for (j = 0; j < n; ++j) {
            row[j] = row[j] + u1i * v1[j] + u2i * v2[j];
        }
    }

    /* Compute A^T*y in cache-friendly tiles. */
    enum { BLOCK = 256 };

    for (i = 0; i < n; i += BLOCK) {
        long k;
        long m = n - i;
        double sums[BLOCK];

        if (m > BLOCK)
            m = BLOCK;

        for (k = 0; k < m; ++k)
            sums[k] = 0.0;

        for (j = 0; j < n; ++j) {
            const double *row = A + j * n + i;
            const double yj = y[j];

            for (k = 0; k < m; ++k)
                sums[k] = sums[k] + row[k] * yj;
        }

        for (k = 0; k < m; ++k)
            x[i + k] = x[i + k] + beta * sums[k];
    }

    for (i = 0; i < n; ++i)
        x[i] = x[i] + z[i];

    /* w = w + alpha*A*x */
    for (i = 0; i < n; ++i) {
        const double *row = A + i * n;
        double sum = 0.0;

        for (j = 0; j < n; ++j)
            sum = sum + row[j] * x[j];

        w[i] = w[i] + alpha * sum;
    }
}
