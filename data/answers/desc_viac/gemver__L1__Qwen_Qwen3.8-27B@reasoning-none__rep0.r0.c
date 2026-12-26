void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* First part: A[i][j] <- A[i][j] + u1[i] * v1[j] + u2[i] * v2[j] */
    for (i = 0; i < n; i++) {
        for (j = 0; j < n; j++) {
            A[i * n + j] += u1[i] * v1[j] + u2[i] * v2[j];
        }
    }

    /* Second part: x[i] <- x[i] + beta * sum over j of A[j][i] * y[j] */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];
        }
        x[i] += beta * sum;
    }

    /* Third part: x[i] <- x[i] + z[i] */
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* Fourth part: w[i] <- w[i] + alpha * sum over j of A[i][j] * x[j] */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
