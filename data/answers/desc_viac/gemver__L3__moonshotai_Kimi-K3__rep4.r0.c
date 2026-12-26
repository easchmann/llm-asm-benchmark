/* gemver: A += u1*v1^T + u2*v2^T;  x += beta*A^T*y + z;  w += alpha*A*x */
void gemver(long n,
            double alpha,
            double beta,
            double *A,
            const double *u1,
            const double *v1,
            const double *u2,
            const double *v2,
            double *w,
            double *x,
            const double *y,
            const double *z)
{
    long i, j;

    /* A += u1 * v1^T + u2 * v2^T */
    for (i = 0; i < n; i++) {
        double *Ai = A + i * n;
        double t1 = u1[i];
        double t2 = u2[i];
        for (j = 0; j < n; j++) {
            Ai[j] += t1 * v1[j] + t2 * v2[j];
        }
    }

    /* x += z */
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* x += beta * A^T * y  (x[i] += beta * y[j] * A[j*n + i]) */
    for (j = 0; j < n; j++) {
        const double *Aj = A + j * n;
        double t = beta * y[j];
        for (i = 0; i < n; i++) {
            x[i] += t * Aj[i];
        }
    }

    /* w += alpha * A * x */
    for (i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        double s = 0.0;
        for (j = 0; j < n; j++) {
            s += Ai[j] * x[j];
        }
        w[i] += alpha * s;
    }
}
