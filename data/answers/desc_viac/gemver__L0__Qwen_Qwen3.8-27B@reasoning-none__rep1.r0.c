void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    /* Step 1: Update A with rank-2 update: A += u1 * v1^T + u2 * v2^T */
    for (long i = 0; i < n; i++) {
        double u1i = u1[i];
        double u2i = u2[i];
        double *Arow = A + i * n;
        for (long j = 0; j < n; j++) {
            Arow[j] += u1i * v1[j] + u2i * v2[j];
        }
    }

    /* Step 2: x += beta * A^T * y */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];
        }
        x[i] += beta * sum;
    }

    /* Step 3: x += z */
    for (long i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* Step 4: w += alpha * A * x */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        const double *Arow = A + i * n;
        for (long j = 0; j < n; j++) {
            sum += Arow[j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
