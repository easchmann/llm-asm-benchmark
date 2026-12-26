void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A = A + u1*v1^T + u2*v2^T */
    for (i = 0; i < n; i++) {
        double *Ai = A + i * n;
        double a1 = u1[i];
        double a2 = u2[i];
        for (j = 0; j < n; j++) {
            Ai[j] += a1 * v1[j] + a2 * v2[j];
        }
    }

    /* x = x + beta*A^T*y + z */
    for (j = 0; j < n; j++) {
        x[j] += z[j];
    }
    for (i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        double t = beta * y[i];
        for (j = 0; j < n; j++) {
            x[j] += t * Ai[j];
        }
    }

    /* w = w + alpha*A*x */
    for (i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        double s = 0.0;
        for (j = 0; j < n; j++) {
            s += Ai[j] * x[j];
        }
        w[i] += alpha * s;
    }
}
