void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;
    double temp1, temp2;
    
    /* Step 1: A = A + u1 v1^T + u2 v2^T */
    for (i = 0; i < n; i++) {
        double ui1 = u1[i];
        double ui2 = u2[i];
        for (j = 0; j < n; j++) {
            A[i * n + j] += ui1 * v1[j] + ui2 * v2[j];
        }
    }
    
    /* Step 2: x = x + beta * A^T * y + z */
    /* First compute A^T * y: (A^T y)[i] = sum_j A[j][i] * y[j] */
    /* We'll store the result temporarily by updating x directly */
    /* x[i] += beta * (A^T y)[i] + z[i] */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];
        }
        x[i] = x[i] + beta * sum + z[i];
    }
    
    /* Step 3: w = w + alpha * A * x */
    /* (A x)[i] = sum_j A[i][j] * x[j] */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        w[i] = w[i] + alpha * sum;
    }
}
