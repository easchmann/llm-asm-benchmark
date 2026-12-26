void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    /*
     * Step 1: Update A by adding outer products of u1*v1^T and u2*v2^T.
     * A = A + u1 * v1^T + u2 * v2^T
     * Since A is row-major, A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
     */
    for (long i = 0; i < n; i++) {
        double u1i = u1[i];
        double u2i = u2[i];
        for (long j = 0; j < n; j++) {
            A[i*n + j] += u1i * v1[j] + u2i * v2[j];
        }
    }

    /*
     * Step 2: Update x.
     * x = x + beta * (A^T * y) + z
     * A^T * y means: for each i, (A^T * y)[i] = sum_j A[j*n + i] * y[j]
     */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[j*n + i] * y[j];
        }
        x[i] += beta * sum + z[i];
    }

    /*
     * Step 3: Update w.
     * w = w + alpha * (A * x_updated)
     * A * x_updated means: for each i, (A * x)[i] = sum_j A[i*n + j] * x[j]
     */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[i*n + j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
