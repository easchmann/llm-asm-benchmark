void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* Step 1: A[i][j] <- A[i][j] + u1[i]*v1[j] + u2[i]*v2[j] */
    for (i = 0; i < n; i++) {
        double ui1 = u1[i];
        double ui2 = u2[i];
        for (j = 0; j < n; j++) {
            A[i * n + j] += ui1 * v1[j] + ui2 * v2[j];
        }
    }

    /* Step 2: x[i] <- x[i] + beta * sum_j A[j][i] * y[j] */
    for (i = 0; i < n; i++) {
        double s = 0.0;
        for (j = 0; j < n; j++) {
            s += A[j * n + i] * y[j];
        }
        x[i] += beta * s;
    }

    /* Step 3: x[i] <- x[i] + z[i] */
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* Step 4: w[i] <- w[i] + alpha * sum_j A[i][j] * x[j] */
    for (i = 0; i < n; i++) {
        double s = 0.0;
        for (j = 0; j < n; j++) {
            s += A[i * n + j] * x[j];
        }
        w[i] += alpha * s;
    }
}
