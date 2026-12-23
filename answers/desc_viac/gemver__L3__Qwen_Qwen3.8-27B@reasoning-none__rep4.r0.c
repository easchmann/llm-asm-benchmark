void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    /*
     * Step 1: Update A by adding outer products of u1*v1 and u2*v2
     * A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
     */
    for (long i = 0; i < n; i++) {
        for (long j = 0; j < n; j++) {
            A[i * n + j] += u1[i] * v1[j] + u2[i] * v2[j];
        }
    }

    /*
     * Step 2: x = x + beta * A^T * y + z
     * First compute A^T * y: result[i] = sum_j A[j][i] * y[j]
     * Then x[i] = x[i] + beta * (A^T * y)[i] + z[i]
     */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];
        }
        x[i] = x[i] + beta * sum + z[i];
    }

    /*
     * Step 3: w = w + alpha * A * x
     * Compute A * x: result[i] = sum_j A[i][j] * x[j]
     * Then w[i] = w[i] + alpha * (A * x)[i]
     */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        w[i] = w[i] + alpha * sum;
    }
}
