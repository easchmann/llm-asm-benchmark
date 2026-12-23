/* gemver: A = A + u1 v1^T + u2 v2^T
 *         x = x + beta A^T y + z
 *         w = w + alpha A x
 * A is stored row-major, element (i,j) at A[i*n + j].
 */
void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    /* The caller guarantees that no two arrays overlap. */
    double *restrict a = A;
    double *restrict xr = x;
    double *restrict wr = w;
    const double *restrict u1r = u1;
    const double *restrict v1r = v1;
    const double *restrict u2r = u2;
    const double *restrict v2r = v2;
    const double *restrict yr = y;
    const double *restrict zr = z;

    long i, j;

    /* Step 1: A = A + u1 v1^T + u2 v2^T */
    for (i = 0; i < n; i++) {
        double *restrict row = a + i * n;
        double t1 = u1r[i];
        double t2 = u2r[i];
        for (j = 0; j < n; j++)
            row[j] = row[j] + t1 * v1r[j] + t2 * v2r[j];
    }

    /* Step 2: x = x + beta A^T y + z */
    for (j = 0; j < n; j++) {
        double sum = 0.0;
        for (i = 0; i < n; i++)
            sum += a[i * n + j] * yr[i];
        xr[j] = xr[j] + beta * sum + zr[j];
    }

    /* Step 3: w = w + alpha A x */
    for (i = 0; i < n; i++) {
        const double *restrict row = a + i * n;
        double sum = 0.0;
        for (j = 0; j < n; j++)
            sum += row[j] * xr[j];
        wr[i] = wr[i] + alpha * sum;
    }
}
