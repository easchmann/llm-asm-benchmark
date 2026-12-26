void gemver(long n, double alpha, double beta, double *A, const double *u1,
            const double *v1, const double *u2, const double *v2,
            double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A = A + u1*v1^T + u2*v2^T */
    for (i = 0; i < n; i++) {
        double *Arow = A + i * n;
        double a = u1[i];
        double b = u2[i];
        for (j = 0; j < n; j++) {
            Arow[j] += a * v1[j] + b * v2[j];
        }
    }

    /* x = x + beta*A^T*y + z */
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }
    for (j = 0; j < n; j++) {
        const double *Arow = A + j * n;
        double t = beta * y[j];
        for (i = 0; i < n; i++) {
            x[i] += t * Arow[i];
        }
    }

    /* w = w + alpha*A*x */
    for (i = 0; i < n; i++) {
        const double *Arow = A + i * n;
        double s = 0.0;
        for (j = 0; j < n; j++) {
            s += Arow[j] * x[j];
        }
        w[i] += alpha * s;
    }
}
