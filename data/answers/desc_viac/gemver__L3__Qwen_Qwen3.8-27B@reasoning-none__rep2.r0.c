void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    /* Step 1: Update A by adding outer products of (u1, v1) and (u2, v2) */
    for (long i = 0; i < n; i++) {
        for (long j = 0; j < n; j++) {
            A[i * n + j] += u1[i] * v1[j] + u2[i] * v2[j];
        }
    }

    /* Step 2: Update x = x + beta * (A^T * y) + z */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        /* Compute (A^T * y)[i] = sum_j A[j][i] * y[j] */
        for (long j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];
        }
        x[i] = x[i] + beta * sum + z[i];
    }

    /* Step 3: Update w = w + alpha * (A * x) */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        /* Compute (A * x)[i] = sum_j A[i][j] * x[j] */
        for (long j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        w[i] = w[i] + alpha * sum;
    }
}
