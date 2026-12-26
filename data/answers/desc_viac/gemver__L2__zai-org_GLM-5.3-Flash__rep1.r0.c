void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* Step 1: A = A + u1 v1^T + u2 v2^T */
    for (i = 0; i < n; i++) {
        double a1 = u1[i];
        double a2 = u2[i];
        double *Ai = A + (long)i * n;
        if (a1 == 0.0 && a2 == 0.0)
            continue;
        if (a2 == 0.0) {
            for (j = 0; j < n; j++)
                Ai[j] += a1 * v1[j];
        } else if (a1 == 0.0) {
            for (j = 0; j < n; j++)
                Ai[j] += a2 * v2[j];
        } else {
            for (j = 0; j < n; j++)
                Ai[j] += a1 * v1[j] + a2 * v2[j];
        }
    }

    /* Step 2: x = x + beta * A^T y + z */
    for (i = 0; i < n; i++)
        x[i] += z[i];
    for (j = 0; j < n; j++) {
        double yj = beta * y[j];
        if (yj == 0.0)
            continue;
        const double *Aj = A + (long)j * n;
        for (i = 0; i < n; i++)
            x[i] += yj * Aj[i];
    }

    /* Step 3: w = w + alpha * A x */
    for (i = 0; i < n; i++) {
        double s = 0.0;
        const double *Ai = A + (long)i * n;
        for (j = 0; j < n; j++)
            s += Ai[j] * x[j];
        w[i] += alpha * s;
    }
}
