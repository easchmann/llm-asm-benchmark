void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    /* Step 1: Update A with rank-2 update: A += u1 * v1^T + u2 * v2^T */
    for (long i = 0; i < n; i++) {
        const double ui1 = u1[i];
        const double ui2 = u2[i];
        for (long j = 0; j < n; j++) {
            A[i * n + j] += ui1 * v1[j] + ui2 * v2[j];
        }
    }

    /* Step 2: x = x + beta * A^T * y */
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

    /* Step 4: w = w + alpha * A * x */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
